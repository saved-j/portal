# Android engine-start investigation

## Conclusion

The reported `8 failed attempts in a row (DioException(connectionError))` is **not**
an attempt by mihomo/FlClashCore to start or connect.  It is a Portal subscription-feed
counter.  In the usual Android case it reaches exactly eight through two subscription
HTTP requests per logical update, repeated four times by the profile retry policy:

```
one _updateWithRetry() job
  4 logical updateProfile() calls (initial call + 2s, 5s, 15s retries)
    2 _updateFrom() calls per logical call
      1. subscription with Android device/HWID headers
      2. same subscription without those headers
  = 8 failed PortalFeed.engine notes
```

`DioException(connectionError)` originates in the Dart HTTP fallback for the
subscription URL.  It is not emitted by the Go core, the Android service, or the
Flutter core MethodChannel.  The counter's wording therefore makes a failed
subscription download look like a failed engine start.

The code does contain a second, user-visible consequence: without a downloaded
valid profile, setup cannot produce a mihomo configuration and the run/listener
cannot be usefully started.  That is a missing-config/subscription-reachability
failure, not an eight-attempt engine-connect loop.

## Exact path that produces eight

1. After bootstrap has awaited `CoreAction.startCore()`, it starts profile refresh in
   the background: `lib/bootstrap.dart:201-206`.
2. `ProfilesAction._updateWithRetry()` (`lib/providers/actions/profiles.dart:104-132`)
   invokes `updateProfile()` once plus up to three retries for transient network
   errors. `DioExceptionType.connectionError` is classified as transient in
   `lib/common/network_error.dart`.
3. `updateProfile()` -> `download()` -> `Profile.update()`.
   `download()` installs `_engineFetch` as the fetch function
   (`lib/providers/actions/profiles.dart:685-692`).
4. On Android `sendDeviceHeaders` defaults to true and `DeviceIdentity` produces
   non-empty Android HWID/OS/model headers (`lib/common/device_identity.dart:29-55`).
   `Profile.update()` first calls `_updateFrom()` with those headers and, after its
   failure, deliberately calls `_updateFrom()` a second time with no headers
   (`lib/models/profile.dart:241-283`).
5. Each `_updateFrom()` calls `_engineFetch`.  It first asks the core to fetch the
   subscription, but catches any core failure/null and falls back to Dio
   (`lib/providers/actions/profiles.dart:710-766`).  The fallback is
   `request.getFileResponseForUrl()` (`lib/common/request.dart:97-119`), which is
   the source of the reported `DioException(connectionError)`.
6. The `catch` around that fetch increments `PortalFeed.engine` *for every physical
   transport request* (`lib/models/profile.dart:333-344`).  Thus the two header
   variants times the four retry attempts produce eight increments. Extra fallback
   URLs can make the number still larger.
7. `FeedStrikes.fail()` has no cap (`lib/core/portal_feed.dart:75-79`), while the
   advertised refusal threshold is only three (`:53`, `:69-70`). `denialOf()`
   prints the raw ever-growing count and the last error (`:130-134`), yielding the
   exact displayed message.

## Actual Android core-start path

The start path is separate and has no Dio call:

```
bootstrap
  -> CoreAction.startCore()                         lib/providers/actions/core.dart:43-56
  -> CoreLib.start()                                lib/core/lib.dart:42-72
     -> Service.init() / native ServicePlugin.initialize()
     -> wait for vpnOptions, then Service.syncState()
  -> CoreAction._applyLifecycleResult()
     -> CoreStatus.connected, then initCore()
     -> Core method getIsInit / initClash            lib/providers/actions/core.dart:26-40,72-78
```

`ServicePlugin` initializes the event listener and native bridge; it does not use
Dio (`android/app/src/main/kotlin/com/follow/clashx/plugins/ServicePlugin.kt:82-112`).
The actual Android listener is later opened only when the service is started:
`ServiceController.start()` calls `Core.startListener()` for a mihomo tunnel
(`android/app/src/main/kotlin/com/follow/clashx/ServiceController.kt:96-156`).

`CoreManager` also is not a start/retry owner.  It registers Core events and mirrors
status/logs; its only restart action is after a native crash
(`lib/manager/core_manager.dart:36-71`, `:143-153`).

Consequently, this log alone is not evidence that the native core bridge failed to
start. `CoreAction` marks the bridge `connected` before `initCore()` as designed;
the eight messages happen only afterwards, in the asynchronous profile refresh.

## Root cause

The root cause of the misleading eight-attempt symptom is incorrect accounting
granularity and presentation:

* A Portal *logical subscription refresh* is counted once for every header variant,
  fallback host, and retry, rather than once for its final outcome.
* The retry policy makes the ordinary no-route case deterministically show eight on
  Android when device headers are available.
* The counter is named/displayed as an engine mode failure even though its error is
  the app's subscription HTTP fallback. A missing subscription then leaves no valid
  configuration for the later service/listener run, which users reasonably interpret
  as "the core never connects."

No code path was found that converts this Dio exception into a native mihomo start
failure. If the core is genuinely not initialized, the relevant evidence will instead
be a `CoreMethod`/MethodChannel error, `init result: false`, `ServicePlugin` error, or
`ServiceController`/`Core.startListener` log.

## Proposed fix

1. Count one `PortalFeed.engine` result per complete `Profile.update()` transaction.
   Remove the `portalFeeds.note(... false ...)` call from `_updateFrom()` and report
   failure only after both the device-header retry and all fallback hosts are exhausted;
   report success once after `saveFile()` succeeds. Preserve the final useful reason.
   This changes the example from eight physical failures to one failed refresh (or,
   if desired, four retry-attempt outcomes), and makes the stated strike limit mean
   what it says.
2. Do not let a feed-strike message stand in for core status. Label it
   "subscription update failed" and show core/service startup failures from the
   MethodChannel/native result separately. The Portal UI should not claim that a
   `DioException` is an engine connection failure.
3. For a stricter UX, cap the displayed strike count at
   `portalFeedStrikeLimit` after the feed becomes blocked, while retaining a separate
   diagnostic counter if needed. This prevents `8/3`-style output.
4. When setup needs a missing profile file, surface that as `configuration unavailable`
   and avoid calling the service/listener until the profile transaction has either
   produced a valid config or reported its own error. This gives the user the real
   prerequisite rather than a false core-start diagnosis.

Recommended regression tests: assert that a connection-error update with non-empty
device headers records one logical feed failure after all variants fail, and assert
that the bootstrap retry schedule cannot produce `8 failed attempts` from one
subscription-refresh operation.

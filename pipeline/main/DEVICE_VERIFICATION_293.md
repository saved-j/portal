# Motorola build 293: partial acceptance, full tutorial blocked

- Installed package: `0.7.86_293a-portal-duo`, versionCode `2026127293`, lastUpdateTime `2026-12-21 19:39:35`; data preserved.
- APK SHA-256: `4d69f42e909783af0c2f250129713f410408e6705ef2107653ae900ad799edf9`; packaged/dist files match and release signature verified.
- Pipeline through patches 30-32: replay/reverse PASS, differing paths 0. Targeted combined Flutter run: 116 passed. Not a full-suite or release sign-off; golden/localization baseline failures reported by children remain outside this targeted run.

## Accepted on device

Missing Simple assignment now opens the localized prompt. Cancel dismisses without starting VPN; Assign opens the Subscriptions root page. The device uses English; the requested exact Russian text is covered by the widget regression/localization source.

Outside the tutorial, the list power action changed both `VK • Yandex • Sber` and the unrelated `Everything else` filter from DIRECT to Auto. Both were restored after testing.

## Full walkthrough findings

Manual replay advanced through stages 1-7 using actual UI controls, including mode selection, three tap/hold changes, three double taps, filter-list open/close, routing-list interactions, connection start, the global measurement action and two distinct row holds.

1. During stage 5, after an earlier activation/deactivation and the tutorial mode simulation, the first power tap still sent DIRECT. Logcat confirmed `bypass deactivate` rather than `activate`. The pending optimistic activation survived a later DIRECT choice and inverted the list power decision after mode-scoped bypass state reset. A new regression sequence fails for three arbitrary filter names (expected Auto pool, actual DIRECT); clearing that pending pick on deactivation makes the targeted suites pass. This follow-up is not in APK 293.
2. After the stage-7 OK, the exceptions target was above the viewport because the dashboard had scrolled to the ping rows. The card used a negative gap origin and its Later/Add buttons appeared under the status area (screen y approximately 40). The final tile step could not be reached by that normal full walkthrough. A focused safe-viewport layout fix with behavioral tests is being prepared; isolated final-step tests did not cover this transition.

Build 293 is not accepted as resolving the complete tutorial/default-DIRECT request. Test process stopped to leave the obstructed overlay; app restarted, the two changed filters restored to DIRECT and verified from their rendered subtitles. VPN service absent, application backgrounded. No app data clearing, Vivo operations or publication.

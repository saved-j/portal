// This is a generated file - do not edit.
//
// Generated from observatory.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

class GetOutboundStatusRequest extends $pb.GeneratedMessage {
  factory GetOutboundStatusRequest() => GetOutboundStatusRequest._();

  GetOutboundStatusRequest._();

  factory GetOutboundStatusRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOutboundStatusRequest()..mergeFromBuffer(data, registry);
  factory GetOutboundStatusRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOutboundStatusRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetOutboundStatusRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.core.app.observatory.command'),
      createEmptyInstance: GetOutboundStatusRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutboundStatusRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutboundStatusRequest copyWith(
          void Function(GetOutboundStatusRequest) updates) =>
      super.copyWith((message) => updates(message as GetOutboundStatusRequest))
          as GetOutboundStatusRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetOutboundStatusRequest() / GetOutboundStatusRequest.new instead')
  static GetOutboundStatusRequest create() => GetOutboundStatusRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetOutboundStatusRequest._();
  @$core.override
  GetOutboundStatusRequest createEmptyInstance() =>
      GetOutboundStatusRequest._();
  @$core.pragma('dart2js:noInline')
  static GetOutboundStatusRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetOutboundStatusRequest>(
          GetOutboundStatusRequest.$_createMessage);
  static GetOutboundStatusRequest? _defaultInstance;
}

class GetOutboundStatusResponse extends $pb.GeneratedMessage {
  factory GetOutboundStatusResponse({
    ObservationResult? status,
  }) {
    final result = GetOutboundStatusResponse._();
    if (status != null) result.status = status;
    return result;
  }

  GetOutboundStatusResponse._();

  factory GetOutboundStatusResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOutboundStatusResponse()..mergeFromBuffer(data, registry);
  factory GetOutboundStatusResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOutboundStatusResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetOutboundStatusResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.core.app.observatory.command'),
      createEmptyInstance: GetOutboundStatusResponse.$_createMessage)
    ..aOM<ObservationResult>(1, _omitFieldNames ? '' : 'status',
        subBuilder: ObservationResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutboundStatusResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOutboundStatusResponse copyWith(
          void Function(GetOutboundStatusResponse) updates) =>
      super.copyWith((message) => updates(message as GetOutboundStatusResponse))
          as GetOutboundStatusResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetOutboundStatusResponse() / GetOutboundStatusResponse.new instead')
  static GetOutboundStatusResponse create() => GetOutboundStatusResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetOutboundStatusResponse._();
  @$core.override
  GetOutboundStatusResponse createEmptyInstance() =>
      GetOutboundStatusResponse._();
  @$core.pragma('dart2js:noInline')
  static GetOutboundStatusResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetOutboundStatusResponse>(
          GetOutboundStatusResponse.$_createMessage);
  static GetOutboundStatusResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ObservationResult get status => $_getN(0);
  @$pb.TagNumber(1)
  set status(ObservationResult value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStatus() => $_has(0);
  @$pb.TagNumber(1)
  void clearStatus() => $_clearField(1);
  @$pb.TagNumber(1)
  ObservationResult ensureStatus() => $_ensure(0);
}

class ObservationResult extends $pb.GeneratedMessage {
  factory ObservationResult({
    $core.Iterable<OutboundStatus>? status,
  }) {
    final result = ObservationResult._();
    if (status != null) result.status.addAll(status);
    return result;
  }

  ObservationResult._();

  factory ObservationResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ObservationResult()..mergeFromBuffer(data, registry);
  factory ObservationResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ObservationResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ObservationResult',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.core.app.observatory.command'),
      createEmptyInstance: ObservationResult.$_createMessage)
    ..pPM<OutboundStatus>(1, _omitFieldNames ? '' : 'status',
        subBuilder: OutboundStatus.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ObservationResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ObservationResult copyWith(void Function(ObservationResult) updates) =>
      super.copyWith((message) => updates(message as ObservationResult))
          as ObservationResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ObservationResult() / ObservationResult.new instead')
  static ObservationResult create() => ObservationResult._();
  static $pb.GeneratedMessage $_createMessage() => ObservationResult._();
  @$core.override
  ObservationResult createEmptyInstance() => ObservationResult._();
  @$core.pragma('dart2js:noInline')
  static ObservationResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ObservationResult>(
          ObservationResult.$_createMessage);
  static ObservationResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<OutboundStatus> get status => $_getList(0);
}

class OutboundStatus extends $pb.GeneratedMessage {
  factory OutboundStatus({
    $core.bool? alive,
    $fixnum.Int64? delay,
    $core.String? outboundTag,
    $fixnum.Int64? lastTryTime,
  }) {
    final result = OutboundStatus._();
    if (alive != null) result.alive = alive;
    if (delay != null) result.delay = delay;
    if (outboundTag != null) result.outboundTag = outboundTag;
    if (lastTryTime != null) result.lastTryTime = lastTryTime;
    return result;
  }

  OutboundStatus._();

  factory OutboundStatus.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OutboundStatus()..mergeFromBuffer(data, registry);
  factory OutboundStatus.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OutboundStatus()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OutboundStatus',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.core.app.observatory.command'),
      createEmptyInstance: OutboundStatus.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'alive')
    ..aInt64(2, _omitFieldNames ? '' : 'delay')
    ..aOS(4, _omitFieldNames ? '' : 'outboundTag')
    ..aInt64(6, _omitFieldNames ? '' : 'lastTryTime')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OutboundStatus clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OutboundStatus copyWith(void Function(OutboundStatus) updates) =>
      super.copyWith((message) => updates(message as OutboundStatus))
          as OutboundStatus;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use OutboundStatus() / OutboundStatus.new instead')
  static OutboundStatus create() => OutboundStatus._();
  static $pb.GeneratedMessage $_createMessage() => OutboundStatus._();
  @$core.override
  OutboundStatus createEmptyInstance() => OutboundStatus._();
  @$core.pragma('dart2js:noInline')
  static OutboundStatus getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<OutboundStatus>(
          OutboundStatus.$_createMessage);
  static OutboundStatus? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get alive => $_getBF(0);
  @$pb.TagNumber(1)
  set alive($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAlive() => $_has(0);
  @$pb.TagNumber(1)
  void clearAlive() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get delay => $_getI64(1);
  @$pb.TagNumber(2)
  set delay($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDelay() => $_has(1);
  @$pb.TagNumber(2)
  void clearDelay() => $_clearField(2);

  @$pb.TagNumber(4)
  $core.String get outboundTag => $_getSZ(2);
  @$pb.TagNumber(4)
  set outboundTag($core.String value) => $_setString(2, value);
  @$pb.TagNumber(4)
  $core.bool hasOutboundTag() => $_has(2);
  @$pb.TagNumber(4)
  void clearOutboundTag() => $_clearField(4);

  @$pb.TagNumber(6)
  $fixnum.Int64 get lastTryTime => $_getI64(3);
  @$pb.TagNumber(6)
  set lastTryTime($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(6)
  $core.bool hasLastTryTime() => $_has(3);
  @$pb.TagNumber(6)
  void clearLastTryTime() => $_clearField(6);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');

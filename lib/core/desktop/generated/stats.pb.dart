// This is a generated file - do not edit.
//
// Generated from stats.proto.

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

class QueryStatsRequest extends $pb.GeneratedMessage {
  factory QueryStatsRequest({
    $core.String? pattern,
    $core.bool? reset,
  }) {
    final result = QueryStatsRequest._();
    if (pattern != null) result.pattern = pattern;
    if (reset != null) result.reset = reset;
    return result;
  }

  QueryStatsRequest._();

  factory QueryStatsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueryStatsRequest()..mergeFromBuffer(data, registry);
  factory QueryStatsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueryStatsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueryStatsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.app.stats.command'),
      createEmptyInstance: QueryStatsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'pattern')
    ..aOB(2, _omitFieldNames ? '' : 'reset')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueryStatsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueryStatsRequest copyWith(void Function(QueryStatsRequest) updates) =>
      super.copyWith((message) => updates(message as QueryStatsRequest))
          as QueryStatsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueryStatsRequest() / QueryStatsRequest.new instead')
  static QueryStatsRequest create() => QueryStatsRequest._();
  static $pb.GeneratedMessage $_createMessage() => QueryStatsRequest._();
  @$core.override
  QueryStatsRequest createEmptyInstance() => QueryStatsRequest._();
  @$core.pragma('dart2js:noInline')
  static QueryStatsRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<QueryStatsRequest>(
          QueryStatsRequest.$_createMessage);
  static QueryStatsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get pattern => $_getSZ(0);
  @$pb.TagNumber(1)
  set pattern($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPattern() => $_has(0);
  @$pb.TagNumber(1)
  void clearPattern() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get reset => $_getBF(1);
  @$pb.TagNumber(2)
  set reset($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReset() => $_has(1);
  @$pb.TagNumber(2)
  void clearReset() => $_clearField(2);
}

class QueryStatsResponse extends $pb.GeneratedMessage {
  factory QueryStatsResponse({
    $core.Iterable<Stat>? stat,
  }) {
    final result = QueryStatsResponse._();
    if (stat != null) result.stat.addAll(stat);
    return result;
  }

  QueryStatsResponse._();

  factory QueryStatsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueryStatsResponse()..mergeFromBuffer(data, registry);
  factory QueryStatsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueryStatsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueryStatsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.app.stats.command'),
      createEmptyInstance: QueryStatsResponse.$_createMessage)
    ..pPM<Stat>(1, _omitFieldNames ? '' : 'stat',
        subBuilder: Stat.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueryStatsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueryStatsResponse copyWith(void Function(QueryStatsResponse) updates) =>
      super.copyWith((message) => updates(message as QueryStatsResponse))
          as QueryStatsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueryStatsResponse() / QueryStatsResponse.new instead')
  static QueryStatsResponse create() => QueryStatsResponse._();
  static $pb.GeneratedMessage $_createMessage() => QueryStatsResponse._();
  @$core.override
  QueryStatsResponse createEmptyInstance() => QueryStatsResponse._();
  @$core.pragma('dart2js:noInline')
  static QueryStatsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<QueryStatsResponse>(
          QueryStatsResponse.$_createMessage);
  static QueryStatsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Stat> get stat => $_getList(0);
}

class Stat extends $pb.GeneratedMessage {
  factory Stat({
    $core.String? name,
    $fixnum.Int64? value,
  }) {
    final result = Stat._();
    if (name != null) result.name = name;
    if (value != null) result.value = value;
    return result;
  }

  Stat._();

  factory Stat.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Stat()..mergeFromBuffer(data, registry);
  factory Stat.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Stat()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Stat',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'xray.app.stats.command'),
      createEmptyInstance: Stat.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aInt64(2, _omitFieldNames ? '' : 'value')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Stat clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Stat copyWith(void Function(Stat) updates) =>
      super.copyWith((message) => updates(message as Stat)) as Stat;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Stat() / Stat.new instead')
  static Stat create() => Stat._();
  static $pb.GeneratedMessage $_createMessage() => Stat._();
  @$core.override
  Stat createEmptyInstance() => Stat._();
  @$core.pragma('dart2js:noInline')
  static Stat getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Stat>(Stat.$_createMessage);
  static Stat? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get value => $_getI64(1);
  @$pb.TagNumber(2)
  set value($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => $_clearField(2);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');

// This is a generated file - do not edit.
//
// Generated from observatory.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'observatory.pb.dart' as $0;

export 'observatory.pb.dart';

@$pb.GrpcServiceName('xray.core.app.observatory.command.ObservatoryService')
class ObservatoryServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  ObservatoryServiceClient(super.channel, {super.options, super.interceptors});

  $grpc.ResponseFuture<$0.GetOutboundStatusResponse> getOutboundStatus(
    $0.GetOutboundStatusRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getOutboundStatus, request, options: options);
  }

  // method descriptors

  static final _$getOutboundStatus = $grpc.ClientMethod<
          $0.GetOutboundStatusRequest, $0.GetOutboundStatusResponse>(
      '/xray.core.app.observatory.command.ObservatoryService/GetOutboundStatus',
      ($0.GetOutboundStatusRequest value) => value.writeToBuffer(),
      $0.GetOutboundStatusResponse.fromBuffer);
}

@$pb.GrpcServiceName('xray.core.app.observatory.command.ObservatoryService')
abstract class ObservatoryServiceBase extends $grpc.Service {
  $core.String get $name =>
      'xray.core.app.observatory.command.ObservatoryService';

  ObservatoryServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.GetOutboundStatusRequest,
            $0.GetOutboundStatusResponse>(
        'GetOutboundStatus',
        getOutboundStatus_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetOutboundStatusRequest.fromBuffer(value),
        ($0.GetOutboundStatusResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.GetOutboundStatusResponse> getOutboundStatus_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetOutboundStatusRequest> $request) async {
    return getOutboundStatus($call, await $request);
  }

  $async.Future<$0.GetOutboundStatusResponse> getOutboundStatus(
      $grpc.ServiceCall call, $0.GetOutboundStatusRequest request);
}

/// Calls a path relative to one Edge Function: `api`, or `notes`. The response
/// body is returned as the client decodes it: JSON as a map, `octet-stream` as
/// bytes.
typedef EdgeCaller =
    Future<Object?> Function(String path, Map<String, Object?> body);

/// GetIt key: EdgeCaller and RpcCaller have the same structural function type.
const edgeCallerInstanceName = 'apiEdgeCaller';

/// GetIt key of the EdgeCaller for the `notes` function (SEC-12). Kept apart
/// from `api` so a heavy PDF request cannot take down video or payments.
const notesEdgeCallerInstanceName = 'notesEdgeCaller';

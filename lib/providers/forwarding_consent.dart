import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

class WindowsTunConsent {
  bool _pending = false;

  Future<bool> prepare(
    Future<Map<String, dynamic>> Function(String, String) rpc,
    bool Function() current,
  ) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return true;
    if (_pending) return false;
    _pending = true;
    try {
      final probe = await rpc('probe', '');
      if (!current()) return false;
      if (probe['code'] == 'ready') return true;
      if (probe['code'] != 'forwarding_consent') return false;
      final adapter = probe['interface'] as String;
      final scope = probe['scope'] as String;
      final nonce = probe['nonce'] as String;
      if (scope.isEmpty || nonce.isEmpty || adapter.isEmpty) return false;
      var action = await preferences.sharingDecision(scope);
      var remember = false;
      if (!current()) return false;
      if (action != 'routes' && action != 'disable') {
        action = await dialogs.showCommonDialog<String>(
          dismissible: false,
          child: StatefulBuilder(
            builder: (context, setState) {
              final l = context.appLocalizations;
              return CommonDialog(
                title: l.sharingTitle,
                stackActions: true,
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l.cancel),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, 'disable'),
                    child: Text(l.sharingDisable),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, 'routes'),
                    child: Text(l.sharingRoutes),
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.sharingPrompt(adapter)),
                    const SizedBox(height: 12),
                    Text(l.sharingRoutesInfo),
                    const SizedBox(height: 8),
                    Text(l.sharingDisableInfo),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(l.sharingRemember),
                      value: remember,
                      onChanged: (value) =>
                          setState(() => remember = value ?? false),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      }
      if (action == null || !current()) return false;
      final reply = await rpc(action, nonce);
      if (reply['code'] != 'ready' || !current()) return false;
      if (remember) await preferences.saveSharingDecision(scope, action);
      return current();
    } finally {
      _pending = false;
    }
  }
}

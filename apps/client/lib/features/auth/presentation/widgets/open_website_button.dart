import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/links/external_link_launcher.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// 'Open the website' for something this app can't do. Without a [url], or
/// when it can't be opened, [fallback] says what to do instead.
class OpenWebsiteButton extends StatefulWidget {
  const OpenWebsiteButton({
    required this.url,
    required this.fallback,
    super.key,
  });

  final Uri? url;
  final String fallback;

  static const label = 'Open the website';

  @override
  State<OpenWebsiteButton> createState() => _OpenWebsiteButtonState();
}

class _OpenWebsiteButtonState extends State<OpenWebsiteButton> {
  bool _failed = false;

  Future<void> _open(Uri url) async {
    final opened = await getIt<ExternalLinkLauncher>()(url);
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s2,
      children: [
        if (url != null)
          LoadingButton(
            label: OpenWebsiteButton.label,
            expanded: true,
            onPressed: () => unawaited(_open(url)),
          ),
        if (url == null || _failed)
          Semantics(liveRegion: true, child: Text(widget.fallback)),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/links/external_link_launcher.dart';
import 'package:sat_east_client/core/links/support_contact.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// 'Contact your teacher', shown only when the build has a contact link. When
/// the link can't be opened, the address is shown instead.
class ContactTeacherButton extends StatefulWidget {
  const ContactTeacherButton({super.key});

  static bool get isAvailable => supportContactUri(Env.supportContact) != null;

  @override
  State<ContactTeacherButton> createState() => _ContactTeacherButtonState();
}

class _ContactTeacherButtonState extends State<ContactTeacherButton> {
  bool _failed = false;

  Future<void> _open(Uri url) async {
    final opened = await getIt<ExternalLinkLauncher>()(url);
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final url = supportContactUri(Env.supportContact);
    if (url == null) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s2,
      children: [
        LoadingButton(
          label: LearningCopy.contactTeacher,
          variant: AppButtonVariant.secondary,
          onPressed: () => unawaited(_open(url)),
        ),
        if (_failed)
          Semantics(
            liveRegion: true,
            child: Text(url.scheme == 'https' ? '$url' : url.path),
          ),
      ],
    );
  }
}

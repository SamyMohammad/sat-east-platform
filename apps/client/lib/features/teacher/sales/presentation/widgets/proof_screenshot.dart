import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

const double _thumbnailHeight = 180;

/// The proof screenshot thumbnail; tap opens it full size. Needs a
/// [ProofImageCubit] above it.
class ProofScreenshot extends StatelessWidget {
  const ProofScreenshot({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ProofImageCubit, ProofImageState>(
        builder: (context, state) => switch (state) {
          ProofImageLoading() => const SizedBox(
            height: _thumbnailHeight,
            child: Center(
              child: CircularProgressIndicator(
                semanticsLabel: SalesCopy.screenshotLoading,
              ),
            ),
          ),
          ProofImageLoaded(:final bytes) => _Thumbnail(bytes: bytes),
          ProofImageMissing() => const _Note(
            icon: AppIcons.unsynced,
            text: SalesCopy.screenshotMissing,
          ),
          ProofImageError() => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s2,
            children: [
              const _Note(
                icon: AppIcons.error,
                text: SalesCopy.screenshotError,
              ),
              LoadingButton(
                label: SalesCopy.screenshotRetry,
                icon: AppIcons.retry,
                variant: AppButtonVariant.tertiary,
                onPressed: () =>
                    unawaited(context.read<ProofImageCubit>().retry()),
              ),
            ],
          ),
        },
      );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpace.s2,
    children: [
      Icon(
        icon,
        size: AppSize.iconSmall,
        color: context.appColors.inkSecondary,
      ),
      Expanded(child: Text(text, textDirection: TextDirection.ltr)),
    ],
  );
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: SalesCopy.screenshotSemantics,
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.card),
      onTap: () => unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => _ZoomDialog(bytes: bytes),
        ),
      ),
      child: Container(
        height: _thumbnailHeight,
        alignment: AlignmentDirectional.centerStart,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: _ProofImage(bytes: bytes, height: _thumbnailHeight),
        ),
      ),
    ),
  );
}

class _ProofImage extends StatelessWidget {
  const _ProofImage({required this.bytes, this.height});

  final Uint8List bytes;
  final double? height;

  @override
  Widget build(BuildContext context) => Image.memory(
    bytes,
    height: height,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => const Padding(
      padding: EdgeInsets.all(AppSpace.s4),
      child: Text(SalesCopy.screenshotUnreadable),
    ),
  );
}

class _ZoomDialog extends StatelessWidget {
  const _ZoomDialog({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(AppSpace.s4),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 6,
            child: Center(child: _ProofImage(bytes: bytes)),
          ),
        ),
        PositionedDirectional(
          top: AppSpace.s2,
          end: AppSpace.s2,
          child: IconButton.filledTonal(
            tooltip: SalesCopy.screenshotClose,
            icon: const Icon(AppIcons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    ),
  );
}

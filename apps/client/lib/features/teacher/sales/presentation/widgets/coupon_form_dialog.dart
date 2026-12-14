import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/teacher_course.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/coupons_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_state.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/dialog_error_notice.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

final _codeFormat = RegExp(r'^[A-Z0-9_-]{3,32}$');

/// Opens the create (null [coupon]) or edit form. Returns true when the
/// coupon was saved. [now] is injectable for the date picker.
Future<bool> showCouponFormDialog(
  BuildContext context, {
  required DateTime Function() now,
  Coupon? coupon,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => BlocProvider<CouponFormCubit>(
      create: (_) {
        final cubit = getIt<CouponFormCubit>();
        unawaited(cubit.loadCourses());
        return cubit;
      },
      child: _CouponFormDialog(coupon: coupon, now: now),
    ),
  );
  return saved ?? false;
}

/// The dropdown value of "All courses".
const _allCourses = '';

class _CouponFormDialog extends StatefulWidget {
  const _CouponFormDialog({required this.coupon, required this.now});

  final Coupon? coupon;
  final DateTime Function() now;

  @override
  State<_CouponFormDialog> createState() => _CouponFormDialogState();
}

class _CouponFormDialogState extends State<_CouponFormDialog> {
  final _code = TextEditingController();
  final _value = TextEditingController();
  final _maxUses = TextEditingController();
  late bool _percent;
  late String _courseId;
  DateTime? _expiresAt;
  bool _submitted = false;

  // What the form showed first, so an untouched value is resent as stored.
  late final bool _initialPercent;
  late final String _initialValue;

  Coupon? get _coupon => widget.coupon;
  bool get _editing => _coupon != null;
  bool get _locked => _coupon?.locked ?? false;

  @override
  void initState() {
    super.initState();
    final coupon = _coupon;
    _percent = switch (coupon?.discount) {
      FixedDiscount() => false,
      _ => true,
    };
    _initialPercent = _percent;
    _initialValue = switch (coupon?.discount) {
      PercentDiscount(:final percent) => '$percent',
      FixedDiscount(:final amountMinor) =>
        amountMinor % 100 == 0
            ? '${amountMinor ~/ 100}'
            : '${amountMinor ~/ 100}.'
                  '${(amountMinor % 100).toString().padLeft(2, '0')}',
      null => '',
    };
    _value.text = _initialValue;
    _code.text = coupon?.code ?? '';
    _maxUses.text = coupon?.maxUses?.toString() ?? '';
    _courseId = coupon?.courseId ?? _allCourses;
    _expiresAt = coupon?.expiresAt;
  }

  @override
  void dispose() {
    _code.dispose();
    _value.dispose();
    _maxUses.dispose();
    super.dispose();
  }

  String get _codeText => _code.text.trim().toUpperCase();

  bool get _codeOk => _editing || _codeFormat.hasMatch(_codeText);

  CouponDiscount? get _discount {
    final text = _value.text.trim();
    final coupon = _coupon;
    if (coupon != null &&
        _percent == _initialPercent &&
        text == _initialValue) {
      return coupon.discount;
    }
    final number = int.tryParse(text);
    if (number == null || number < 1) return null;
    if (_percent) return number <= 99 ? PercentDiscount(number) : null;
    return FixedDiscount(number * 100);
  }

  /// Null means "no limit"; false means the text is not valid.
  ({bool ok, int? value}) get _maxUsesValue {
    final text = _maxUses.text.trim();
    if (text.isEmpty) return (ok: true, value: null);
    final number = int.tryParse(text);
    if (number == null || number < 1) return (ok: false, value: null);
    return (ok: true, value: number);
  }

  void _save() {
    setState(() => _submitted = true);
    final discount = _discount;
    final maxUses = _maxUsesValue;
    if (!_codeOk || discount == null || !maxUses.ok) return;
    final coupon = _coupon;
    unawaited(
      context.read<CouponFormCubit>().save(
        CouponDraft(
          id: coupon?.id,
          code: coupon?.code ?? _codeText,
          courseId: _courseId == _allCourses ? null : _courseId,
          discount: discount,
          maxUses: maxUses.value,
          expiresAt: _expiresAt,
          active: coupon?.active ?? true,
        ),
      ),
    );
  }

  Future<void> _pickDay() async {
    final today = DateUtils.dateOnly(widget.now());
    final current = _expiresAt == null ? null : couponLastDay(_expiresAt!);
    final first = current != null && current.isBefore(today) ? current : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: first,
      lastDate: DateTime(today.year + 10, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    setState(() => _expiresAt = couponExpiryInstant(picked));
  }

  List<DropdownMenuItem<String>> _courseItems(List<TeacherCourse> courses) {
    final stored = _coupon;
    return [
      const DropdownMenuItem(
        value: _allCourses,
        child: Text(CouponsCopy.allCourses),
      ),
      for (final course in courses)
        DropdownMenuItem(
          value: course.id,
          child: Text(
            course.isPublished
                ? course.title
                : '${course.title}${CouponsCopy.draftSuffix}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      // A course the list does not return must not break the dropdown.
      if (stored?.courseId != null &&
          courses.every((c) => c.id != stored!.courseId))
        DropdownMenuItem(
          value: stored!.courseId,
          child: Text(stored.courseTitle ?? CouponsCopy.allCourses),
        ),
    ];
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<CouponFormCubit, CouponFormState>(
    listenWhen: (a, b) => !a.saved && b.saved,
    listener: (context, _) => Navigator.of(context).pop(true),
    builder: (context, state) {
      final theme = Theme.of(context);
      final error = state.error;
      final ready = state.coursesPhase == FormCoursesPhase.loaded;
      final expiresAt = _expiresAt;
      final lastDay = expiresAt == null
          ? CouponsCopy.noExpiry
          : CouponsCopy.lastDay(expiresAt);
      return PopScope(
        canPop: !state.saving,
        child: AppDialog(
          title: _editing ? CouponsCopy.editTitle : CouponsCopy.createTitle,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s4,
            children: [
              if (error != null)
                DialogErrorNotice(
                  key: const Key('coupon-form-error'),
                  message: CouponsCopy.saveError(error.code),
                ),
              TextField(
                key: const Key('coupon-code'),
                controller: _code,
                enabled: !_editing && !state.saving,
                textCapitalization: TextCapitalization.characters,
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9_-]')),
                  LengthLimitingTextInputFormatter(32),
                  _UpperCaseFormatter(),
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: CouponsCopy.codeLabel,
                  helperText: _editing
                      ? CouponsCopy.codeFixed
                      : CouponsCopy.codeHint,
                  helperMaxLines: 2,
                  errorText: _submitted && !_codeOk
                      ? CouponsCopy.codeInvalid
                      : null,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.s2,
                children: [
                  Semantics(
                    label: CouponsCopy.typeLabel,
                    child: Wrap(
                      spacing: AppSpace.s2,
                      runSpacing: AppSpace.s2,
                      children: [
                        ChoiceChip(
                          key: const Key('coupon-type-percent'),
                          label: const Text(CouponsCopy.typePercent),
                          selected: _percent,
                          onSelected: _locked || state.saving
                              ? null
                              : (_) => setState(() => _percent = true),
                        ),
                        ChoiceChip(
                          key: const Key('coupon-type-fixed'),
                          label: const Text(CouponsCopy.typeFixed),
                          selected: !_percent,
                          onSelected: _locked || state.saving
                              ? null
                              : (_) => setState(() => _percent = false),
                        ),
                      ],
                    ),
                  ),
                  TextField(
                    key: const Key('coupon-value'),
                    controller: _value,
                    enabled: !_locked && !state.saving,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(7),
                    ],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: _percent
                          ? CouponsCopy.percentLabel
                          : CouponsCopy.amountLabel,
                      hintText: _percent
                          ? CouponsCopy.percentHint
                          : CouponsCopy.amountHint,
                      prefixText: _percent ? null : 'EGP ',
                      suffixText: _percent ? '%' : null,
                      errorText: _submitted && _discount == null
                          ? (_percent
                                ? CouponsCopy.percentInvalid
                                : CouponsCopy.amountInvalid)
                          : null,
                      errorMaxLines: 2,
                    ),
                  ),
                ],
              ),
              if (state.coursesPhase == FormCoursesPhase.error)
                DialogErrorNotice(
                  key: const Key('coupon-courses-error'),
                  message: CouponsCopy.coursesLoadError,
                  actionLabel: CouponsCopy.retry,
                  onAction: () =>
                      unawaited(context.read<CouponFormCubit>().loadCourses()),
                )
              else
                DropdownButtonFormField<String>(
                  key: const Key('coupon-course'),
                  initialValue: _courseId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: CouponsCopy.courseLabel,
                  ),
                  items: _courseItems(state.courses),
                  onChanged: _locked || state.saving || !ready
                      ? null
                      : (value) =>
                            setState(() => _courseId = value ?? _courseId),
                ),
              if (_locked)
                Text(
                  CouponsCopy.lockedNote,
                  key: const Key('coupon-locked-note'),
                  style: theme.textTheme.bodySmall,
                ),
              TextField(
                key: const Key('coupon-max-uses'),
                controller: _maxUses,
                enabled: !state.saving,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(7),
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: CouponsCopy.maxUsesLabel,
                  hintText: CouponsCopy.maxUsesHint,
                  errorText: _submitted && !_maxUsesValue.ok
                      ? CouponsCopy.maxUsesInvalid
                      : null,
                  errorMaxLines: 2,
                ),
              ),
              Wrap(
                spacing: AppSpace.s2,
                runSpacing: AppSpace.s2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${CouponsCopy.lastDayLabel}: $lastDay',
                    key: const Key('coupon-last-day'),
                    style: theme.textTheme.bodyLarge,
                  ),
                  LoadingButton(
                    key: const Key('coupon-pick-day'),
                    label: CouponsCopy.pickDay,
                    variant: AppButtonVariant.secondary,
                    onPressed: state.saving
                        ? null
                        : () => unawaited(_pickDay()),
                  ),
                  if (_expiresAt != null)
                    LoadingButton(
                      key: const Key('coupon-clear-day'),
                      label: CouponsCopy.clearDay,
                      variant: AppButtonVariant.tertiary,
                      onPressed: state.saving
                          ? null
                          : () => setState(() => _expiresAt = null),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: state.saving
                  ? null
                  : () => Navigator.of(context).pop(false),
              child: const Text(CouponsCopy.cancel),
            ),
            LoadingButton(
              key: const Key('coupon-save'),
              label: CouponsCopy.save,
              isLoading: state.saving,
              onPressed: ready ? _save : null,
            ),
          ],
        ),
      );
    },
  );
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

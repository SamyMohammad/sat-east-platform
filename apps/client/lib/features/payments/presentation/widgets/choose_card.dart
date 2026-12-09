import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/payment_limits.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/checkout_card.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Method, test date and coupon, then Buy. [onBuy] gets the raw field values;
/// the cubit validates and the server re-validates.
class ChooseCard extends StatefulWidget {
  const ChooseCard({
    required this.state,
    required this.onBuy,
    super.key,
    this.now = DateTime.now,
  });

  final CheckoutChoose state;
  final void Function(PaymentMethod method, DateTime date, String coupon) onBuy;
  final DateTime Function() now;

  @override
  State<ChooseCard> createState() => _ChooseCardState();
}

class _ChooseCardState extends State<ChooseCard> {
  final _coupon = TextEditingController();
  final _dateText = TextEditingController();
  PaymentMethod _method = PaymentMethod.instapay;
  DateTime? _date;
  bool _dateMissing = false;

  @override
  void dispose() {
    _coupon.dispose();
    _dateText.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(widget.now());
    // The server range starts yesterday; the picker offers today onward.
    final last = DateTime(
      today.year,
      today.month,
      today.day + PaymentLimits.testDateMaxDaysDefault,
    );
    final selected = _date;
    final date = await showDatePicker(
      context: context,
      initialDate: selected == null || selected.isBefore(today)
          ? today
          : selected.isAfter(last)
          ? last
          : selected,
      firstDate: today,
      lastDate: last,
      currentDate: today,
    );
    if (!mounted || date == null) return;
    setState(() {
      _date = date;
      _dateMissing = false;
      _dateText.text = MaterialLocalizations.of(context).formatMediumDate(date);
    });
  }

  void _buy() {
    final date = _date;
    if (date == null) {
      setState(() => _dateMissing = true);
      return;
    }
    widget.onBuy(_method, date, _coupon.text);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final theme = Theme.of(context);
    final busy = state.isSubmitting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s4,
      children: [
        if (state.notice case final notice?)
          AppBanner(
            message: switch (notice) {
              CheckoutNotice.previousExpired => PaymentsCopy.noticeExpired,
              CheckoutNotice.previousCancelled => PaymentsCopy.noticeCancelled,
            },
          ),
        CheckoutCard(
          title: PaymentsCopy.chooseTitle,
          children: [
            Text(state.course.title, style: theme.textTheme.titleLarge),
            Text(formatPrice(state.price), style: theme.textTheme.titleMedium),
            Text(PaymentsCopy.methodLabel, style: theme.textTheme.labelLarge),
            Wrap(
              spacing: AppSpace.s2,
              runSpacing: AppSpace.s2,
              children: [
                for (final method in PaymentMethod.values)
                  AppChip(
                    label: PaymentsCopy.methodName(method),
                    kind: AppChipKind.filter,
                    selected: _method == method,
                    onSelected: busy
                        ? null
                        : (_) => setState(() => _method = method),
                  ),
              ],
            ),
            TextField(
              controller: _dateText,
              enabled: !busy,
              readOnly: true,
              onTap: () => unawaited(_pickDate()),
              decoration: InputDecoration(
                labelText: PaymentsCopy.dateLabel,
                errorText: _dateMissing ? PaymentsCopy.dateMissing : null,
                suffixIcon: const Icon(AppIcons.calendar),
              ),
            ),
            AuthTextField(
              label: PaymentsCopy.couponLabel,
              controller: _coupon,
              textInputAction: TextInputAction.done,
            ),
            LoadingButton(
              label: PaymentsCopy.buy,
              expanded: true,
              isLoading: busy,
              onPressed: _buy,
              errorText: state.actionError == null
                  ? null
                  : PaymentsCopy.errorBody(state.actionError!.code),
            ),
          ],
        ),
      ],
    );
  }
}

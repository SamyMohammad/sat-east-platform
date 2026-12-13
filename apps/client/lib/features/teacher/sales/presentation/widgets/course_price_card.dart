import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/price_input.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// One course: title, code, current price and the whole-pound field.
class CoursePriceCard extends StatefulWidget {
  const CoursePriceCard({
    required this.price,
    required this.row,
    required this.onSave,
    super.key,
  });

  final CoursePrice price;
  final PriceRowState row;

  /// Called with the pounds the teacher typed.
  final ValueChanged<String> onSave;

  @override
  State<CoursePriceCard> createState() => _CoursePriceCardState();
}

class _CoursePriceCardState extends State<CoursePriceCard> {
  final _controller = TextEditingController();

  @override
  void didUpdateWidget(CoursePriceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A save that went through empties the field: the list now shows the
    // amount that was typed. (Comparing amounts, not the saving flag, because
    // a fast answer can finish within one frame.)
    final saved = widget.price.amountMinor;
    final amountNowShown =
        saved != null &&
        saved != oldWidget.price.amountMinor &&
        saved == poundsToMinor(_controller.text);
    final slowSaveDone =
        oldWidget.row.saving && !widget.row.saving && widget.row.error == null;
    if (amountNowShown || slowSaveDone) _controller.clear();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (poundsToMinor(_controller.text) == null || widget.row.saving) return;
    widget.onSave(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final price = widget.price;
    final current = price.hasPrice
        ? formatPrice(
            Price(currency: price.currency!, amountMinor: price.amountMinor!),
          )
        : SalesCopy.noPrice;
    final error = widget.row.error;
    return SalesCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: [
          Wrap(
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(price.title, style: theme.textTheme.titleMedium),
              if (!price.isPublished) const AppChip(label: SalesCopy.draftChip),
            ],
          ),
          Text(price.code, style: theme.textTheme.bodySmall),
          Text(
            current,
            key: Key('price-current-${price.courseId}'),
            style: theme.textTheme.titleLarge,
          ),
          Wrap(
            spacing: AppSpace.s3,
            runSpacing: AppSpace.s2,
            children: [
              SizedBox(
                width: 200,
                child: TextField(
                  key: Key('price-field-${price.courseId}'),
                  controller: _controller,
                  enabled: !widget.row.saving,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(maxPriceDigits),
                  ],
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: SalesCopy.priceFieldLabel,
                    hintText: SalesCopy.priceFieldHint,
                    prefixText: '${SalesCopy.priceCurrency} ',
                    errorText: error == null
                        ? null
                        : SalesCopy.priceError(error.code),
                    errorMaxLines: 2,
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, value, _) => Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s1),
                  child: LoadingButton(
                    key: Key('price-save-${price.courseId}'),
                    label: SalesCopy.savePrice,
                    isLoading: widget.row.saving,
                    onPressed: poundsToMinor(value.text) == null
                        ? null
                        : _submit,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

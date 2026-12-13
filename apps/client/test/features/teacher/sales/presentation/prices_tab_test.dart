import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/prices_tab.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../sales_fixtures.dart';

late FakeSalesRepository repo;

Future<void> _pump(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: PricesTab()),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _priceField(String id) => find.byKey(Key('price-field-$id'));
Finder _priceSave(String id) => find.byKey(Key('price-save-$id'));
Finder _transferField(String name) => find.byKey(Key('transfer-field-$name'));
Finder _transferSave() => find.byKey(const Key('transfer-save'));

Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<LoadingButton>(button).onPressed != null;

void main() {
  setUp(() {
    repo = FakeSalesRepository()
      ..prices = [
        coursePrice(),
        coursePrice(
          id: 'c2',
          title: 'EST Math',
          published: false,
          amount: null,
        ),
      ]
      ..transfer = sampleTransfer;
    registerSalesFakes(repository: repo);
  });
  tearDown(unregisterSalesFakes);

  for (final width in [360.0, 1280.0]) {
    group('ADM-05 at ${width.toInt()}', () {
      testWidgets('ADM-05: lists each course with its price', (tester) async {
        await _pump(tester, width: width);
        expect(find.text('Course prices'), findsOneWidget);
        expect(
          find.text('Existing requests keep their price.'),
          findsOneWidget,
        );
        expect(find.text('SAT Math'), findsOneWidget);
        expect(find.text('EST Math'), findsOneWidget);
        expect(find.text('Draft'), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('price-current-c1'))).data,
          contains('1,200'),
        );
        expect(find.text('No price set'), findsOneWidget);
      });

      testWidgets('ADM-05: shows a skeleton while loading', (tester) async {
        repo.pricesGate = Completer();
        repo.transferGate = Completer();
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: PricesTab()),
          ),
        );
        await tester.pump();
        expect(find.byType(AppSkeleton), findsNWidgets(2));
        expect(find.text('SAT Math'), findsNothing);
        repo.pricesGate!.complete(Success(repo.prices));
        repo.transferGate!.complete(Success(repo.transfer));
        await tester.pumpAndSettle();
        expect(find.text('SAT Math'), findsOneWidget);
      });

      testWidgets('ADM-05: shows the empty state without courses', (
        tester,
      ) async {
        repo.prices = [];
        await _pump(tester, width: width);
        expect(find.text('No courses yet'), findsOneWidget);
      });

      testWidgets('ADM-05: shows an error and retries', (tester) async {
        repo.pricesError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load prices"), findsOneWidget);
        expect(
          find.text('Check your connection and try again.'),
          findsOneWidget,
        );
        repo.pricesError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('SAT Math'), findsOneWidget);
        expect(repo.pricesCalls, 2);
      });

      testWidgets('ADM-05: saves whole pounds as minor units', (tester) async {
        await _pump(tester, width: width);
        expect(_enabled(tester, _priceSave('c2')), isFalse);
        await _type(tester, _priceField('c2'), '450');
        expect(_enabled(tester, _priceSave('c2')), isTrue);
        repo.prices = [
          coursePrice(),
          coursePrice(
            id: 'c2',
            title: 'EST Math',
            published: false,
            amount: 45000,
          ),
        ];
        await _tap(tester, _priceSave('c2'));
        expect(repo.priceSets.single, ('c2', 45000));
        expect(find.text('Price saved'), findsOneWidget);
        expect(find.text('No price set'), findsNothing);
        expect(
          tester.widget<TextField>(_priceField('c2')).controller!.text,
          isEmpty,
        );
      });

      testWidgets('ADM-05: the field accepts digits only', (tester) async {
        await _pump(tester, width: width);
        await _type(tester, _priceField('c1'), '12.5a');
        expect(
          tester.widget<TextField>(_priceField('c1')).controller!.text,
          '125',
        );
      });

      for (final text in ['0', '00']) {
        testWidgets('ADM-05: "$text" cannot be saved', (tester) async {
          await _pump(tester, width: width);
          await _type(tester, _priceField('c1'), text);
          expect(_enabled(tester, _priceSave('c1')), isFalse);
          expect(repo.priceSets, isEmpty);
        });
      }

      testWidgets('ADM-05: a server error shows under the field', (
        tester,
      ) async {
        repo.setPriceResult = const Failure(AppError(ErrorCodes.invalidInput));
        await _pump(tester, width: width);
        await _type(tester, _priceField('c1'), '10');
        await _tap(tester, _priceSave('c1'));
        expect(
          find.text('Enter a whole number of pounds above 0.'),
          findsOneWidget,
        );
        expect(find.text('Price saved'), findsNothing);
        expect(
          tester.widget<TextField>(_priceField('c1')).controller!.text,
          '10',
          reason: 'the teacher keeps what they typed',
        );
      });

      testWidgets('ADM-05: shows the saving state on the row', (tester) async {
        await _pump(tester, width: width);
        repo.setPriceGate = Completer();
        await _type(tester, _priceField('c1'), '10');
        await tester.ensureVisible(_priceSave('c1'));
        await tester.tap(_priceSave('c1'));
        await tester.pump();
        expect(tester.widget<TextField>(_priceField('c1')).enabled, isFalse);
        repo.setPriceGate!.complete(const Success(null));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(_priceField('c1')).enabled, isTrue);
      });

      testWidgets('ADM-05: shows the saved transfer details', (tester) async {
        await _pump(tester, width: width);
        expect(find.text('Transfer details'), findsOneWidget);
        expect(find.text('InstaPay'), findsOneWidget);
        expect(find.text('Wallet'), findsOneWidget);
        expect(find.text('sara@instapay'), findsOneWidget);
        expect(find.text('01012345678'), findsOneWidget);
        expect(find.text('Vodafone Cash'), findsOneWidget);
        expect(_enabled(tester, _transferSave()), isFalse);
      });

      testWidgets('ADM-05: saves edited transfer details', (tester) async {
        await _pump(tester, width: width);
        await _type(tester, _transferField('walletNumber'), ' 01099999999 ');
        expect(_enabled(tester, _transferSave()), isTrue);
        await _tap(tester, _transferSave());
        expect(repo.transferSaves.single.wallet.number, '01099999999');
        expect(repo.transferSaves.single.instapay.ipa, 'sara@instapay');
        expect(find.text('Transfer details saved'), findsOneWidget);
        expect(_enabled(tester, _transferSave()), isFalse);
        expect(find.text('01099999999'), findsOneWidget);
      });

      testWidgets('ADM-05: discard restores the saved values', (tester) async {
        await _pump(tester, width: width);
        await _type(tester, _transferField('instapayIpa'), 'other@x');
        await _tap(tester, find.text('Discard'));
        expect(find.text('sara@instapay'), findsOneWidget);
        expect(find.text('other@x'), findsNothing);
        expect(repo.transferSaves, isEmpty);
      });

      testWidgets('ADM-05: a save error shows and keeps the edit', (
        tester,
      ) async {
        repo.saveTransferError = const AppError(ErrorCodes.invalidInput);
        await _pump(tester, width: width);
        await _type(tester, _transferField('walletNumber'), '0100');
        await _tap(tester, _transferSave());
        expect(
          find.text('Each value can be up to 100 characters.'),
          findsOneWidget,
        );
        expect(find.text('0100'), findsOneWidget);
        expect(find.text('Transfer details saved'), findsNothing);
        expect(_enabled(tester, _transferSave()), isTrue);
      });

      testWidgets('ADM-05: a failed details load shows an error', (
        tester,
      ) async {
        repo.transferError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load transfer details"), findsOneWidget);
        repo.transferError = null;
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('sara@instapay'), findsOneWidget);
      });

      testWidgets('ADM-05: transfer fields stop at 100 characters', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await _type(tester, _transferField('walletProvider'), 'x' * 120);
        expect(
          tester
              .widget<TextField>(_transferField('walletProvider'))
              .controller!
              .text,
          hasLength(100),
        );
      });
    });
  }
}

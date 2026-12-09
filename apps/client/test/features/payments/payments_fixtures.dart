import 'dart:typed_data';

import 'package:sat_east_client/core/files/file_picker_service.dart';

Map<String, Object?> orderJson({
  String status = 'awaiting_payment',
  String method = 'instapay',
  Object? receiver = const {'ipa': 'amr@instapay', 'receiver_name': 'Amr'},
  String courseId = 'course-1',
  String id = 'order-1',
}) => {
  'id': id,
  'course_id': courseId,
  'status': status,
  'course_title': 'SAT Math',
  'course_slug': 'sat-math',
  'amount_minor': 150000,
  'currency': 'EGP',
  'payment_method': method,
  'target_test_date': '2027-03-15',
  'expires_at': '2026-12-12T10:00:00+00:00',
  'created_at': '2026-12-09T10:00:00+00:00',
  'decided_at': null,
  'reject_reason': null,
  'receiver': receiver,
};

Map<String, Object?> createOrderPayload() => {
  'ok': true,
  'order': {
    'id': 'order-1',
    'course_id': 'course-1',
    'status': 'awaiting_payment',
    'amount_minor': 150000,
    'currency': 'EGP',
    'payment_method': 'wallet',
    'target_test_date': '2027-03-15',
    'expires_at': '2026-12-12T10:00:00+00:00',
    'coupon_code': null,
  },
  'receiver': {
    'number': '0100',
    'provider': 'Vodafone',
    'receiver_name': 'Amr',
  },
};

PickedImage image({String mime = 'image/png'}) => PickedImage(
  name: 'proof.png',
  bytes: Uint8List.fromList([1, 2, 3]),
  mimeType: mime,
);

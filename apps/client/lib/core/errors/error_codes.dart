/// Error codes from `docs/07` §9 plus client-only auth/transport codes.
abstract final class ErrorCodes {
  static const notAuthenticated = 'not_authenticated';
  static const forbidden = 'forbidden';
  static const invalidInput = 'invalid_input';
  static const inUse = 'in_use';
  static const versionConflict = 'version_conflict';
  static const deviceLimit = 'device_limit';
  static const deviceRevoked = 'device_revoked';
  static const rateLimited = 'rate_limited';
  static const internal = 'internal';
  static const notEnrolled = 'not_enrolled';
  static const accessExpired = 'access_expired';
  static const topicLocked = 'topic_locked';
  static const poolExhausted = 'pool_exhausted';
  static const practiceNeeded = 'practice_needed';
  static const homeworkNeeded = 'homework_needed';
  static const reviewNeeded = 'review_needed';
  static const attemptClosed = 'attempt_closed';
  static const attemptNotSubmitted = 'attempt_not_submitted';
  static const notesNeeded = 'notes_needed';
  static const videoNeeded = 'video_needed';

  /// Another player took this account's single video stream (SEC-11).
  static const playbackSuperseded = 'playback_superseded';
  static const quotaExceeded = 'quota_exceeded';
  static const cooldownActive = 'cooldown_active';
  static const deadlinePassed = 'deadline_passed';
  static const codeInvalid = 'code_invalid';
  static const codeUsed = 'code_used';
  static const alreadyEnrolled = 'already_enrolled';
  static const mockFormPublished = 'mock_form_published';
  static const mockLocked = 'mock_locked';
  static const mockNoneAvailable = 'mock_none_available';
  static const mockSettingsInvalid = 'mock_settings_invalid';
  static const studentNotFound = 'student_not_found';
  static const studentHasOrders = 'student_has_orders';
  static const orderOpenExists = 'order_open_exists';
  static const courseNotFound = 'course_not_found';
  static const priceUnavailable = 'price_unavailable';
  static const invalidCoupon = 'invalid_coupon';
  static const orderNotFound = 'order_not_found';
  static const orderNotOpen = 'order_not_open';
  static const proofMissing = 'proof_missing';
  static const orderExpired = 'order_expired';
  static const duplicateReference = 'duplicate_reference';
  static const invalidState = 'invalid_state';
  static const refundWindowClosed = 'refund_window_closed';
  static const couponNotFound = 'coupon_not_found';
  static const couponCodeTaken = 'coupon_code_taken';
  static const couponCoversPrice = 'coupon_covers_price';
  static const wrongPassword = 'wrong_password';
  static const accountHasOpenPayment = 'account_has_open_payment';
  static const deletionScheduled = 'deletion_scheduled';

  // Client-only (GoTrue / transport).
  static const invalidCredentials = 'invalid_credentials';
  static const emailNotConfirmed = 'email_not_confirmed';
  static const emailTaken = 'email_taken';
  static const weakPassword = 'weak_password';

  /// GoTrue rejected the Turnstile token (missing, expired or invalid).
  static const captchaFailed = 'captcha_failed';
  static const linkExpired = 'link_expired';

  /// A recovery link opened where its PKCE verifier was never saved.
  static const linkOtherDevice = 'link_other_device';
  static const network = 'network';
  static const unsupported = 'unsupported';

  /// The user dismissed a picker; callers keep their previous state.
  static const cancelled = 'cancelled';

  /// A payment proof object is gone from storage (client-only; a reviewer
  /// sees "Screenshot no longer available", not an error).
  static const proofNotFound = 'proof_not_found';

  /// A picked image is not JPEG, PNG or WebP (checked from magic bytes).
  static const invalidFileType = 'invalid_file_type';

  /// Storage rejected a payment proof as over the bucket's size limit.
  static const proofTooLarge = 'proof_too_large';

  // Client-only notes upload checks (UX; the bucket re-validates).
  static const notesPdfRequired = 'notes_pdf_required';
  static const notesTooLarge = 'notes_too_large';
  static const notesInvalidPdf = 'notes_invalid_pdf';
  static const notesCleanupFailed = 'notes_cleanup_failed';

  // Client-only teacher video upload checks and browser pipeline failures
  // (UX limits; the server re-validates every reservation).
  static const videoTooLarge = 'video_too_large';
  static const videoTooLong = 'video_too_long';
  static const videoTranscodeFailed = 'video_transcode_failed';
  static const videoUploadFailed = 'video_upload_failed';

  /// The ffmpeg core could not be fetched or failed its SHA-256 check.
  static const videoEngineLoadFailed = 'video_engine_load_failed';

  /// Upload failed and the pending reservation could not be removed.
  static const videoCleanupFailed = 'video_cleanup_failed';

  static const _serverCodes = <String>{
    notAuthenticated,
    forbidden,
    invalidInput,
    inUse,
    versionConflict,
    deviceLimit,
    deviceRevoked,
    rateLimited,
    internal,
    notEnrolled,
    accessExpired,
    topicLocked,
    poolExhausted,
    practiceNeeded,
    homeworkNeeded,
    reviewNeeded,
    attemptClosed,
    attemptNotSubmitted,
    notesNeeded,
    notesInvalidPdf,
    videoNeeded,
    playbackSuperseded,
    quotaExceeded,
    cooldownActive,
    deadlinePassed,
    codeInvalid,
    codeUsed,
    alreadyEnrolled,
    mockFormPublished,
    mockLocked,
    mockNoneAvailable,
    mockSettingsInvalid,
    studentNotFound,
    studentHasOrders,
    orderOpenExists,
    courseNotFound,
    priceUnavailable,
    invalidCoupon,
    orderNotFound,
    orderNotOpen,
    proofMissing,
    orderExpired,
    duplicateReference,
    invalidState,
    refundWindowClosed,
    couponNotFound,
    couponCodeTaken,
    couponCoversPrice,
    wrongPassword,
    accountHasOpenPayment,
    deletionScheduled,
  };

  /// Whether [code] is a `docs/07` §9 server code.
  static bool isServerCode(String code) => _serverCodes.contains(code);
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// A calendar day as "31 Dec 2026" (English, left to right).
String formatSalesDay(DateTime day) =>
    '${day.day} ${_months[day.month - 1]} ${day.year}';

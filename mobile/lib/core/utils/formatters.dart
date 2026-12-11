import 'package:intl/intl.dart';

final _lkrFormatter = NumberFormat('#,##0', 'en_US');

String formatLkr(int amount) => 'LKR ${_lkrFormatter.format(amount)}';

const List<String> kMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> kMonthShort = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

String monthLabel(int year, int month) {
  final idx = (month - 1).clamp(0, 11);
  return '${kMonthNames[idx]} $year';
}

String formatDateShort(DateTime? dt) {
  if (dt == null) return '-';
  return DateFormat('dd MMM yyyy').format(dt.toLocal());
}

String formatDateTimeShort(DateTime? dt) {
  if (dt == null) return '-';
  return DateFormat('dd MMM yyyy • hh:mm a').format(dt.toLocal());
}

String paymentMethodLabel(String method) {
  switch (method) {
    case 'CASH':
      return 'Cash';
    case 'CARD':
      return 'Card (Desk)';
    case 'ONLINE_PAYHERE':
      return 'PayHere Online';
    default:
      return method;
  }
}

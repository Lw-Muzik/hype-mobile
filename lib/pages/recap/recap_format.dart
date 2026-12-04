/// How the recap writes dates, durations and counts.
library;

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// "5 Sep"
String dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1].substring(0, 3)}';

/// "5 Sep to 31 Dec", or just the one day when they are the same.
String daySpan(DateTime from, DateTime to) {
  final start = dayMonth(from);
  final end = dayMonth(to);
  return start == end ? start : '$start to $end';
}

/// "5 September"
String longDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "3,482"
String thousands(int n) => '$n'.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );

/// "1 play", "12 plays"
String count(int n, String noun) => '${thousands(n)} $noun${n == 1 ? '' : 's'}';

/// Minutes up to an hour and a half, whole hours after.
String spoken(int ms) {
  final minutes = ms ~/ 60000;
  return minutes < 90
      ? count(minutes, 'minute')
      : count((minutes / 60).round(), 'hour');
}

/// "midnight", "7 am", "noon", "11 pm"
String clockHour(int hour) => switch (hour) {
      0 => 'midnight',
      12 => 'noon',
      < 12 => '$hour am',
      _ => '${hour - 12} pm',
    };

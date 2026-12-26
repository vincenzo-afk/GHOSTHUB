import 'dart:math';

/// A made-up person for sign-up forms that ask for more than they need.
class SignUpDetails {
  final String firstName;
  final String lastName;
  final String username;
  final DateTime birthDate;

  const SignUpDetails({
    required this.firstName,
    required this.lastName,
    required this.username,
    required this.birthDate,
  });

  static const _firstNames = [
    'Alex', 'Andrea', 'Ariel', 'Blake', 'Cameron', 'Casey', 'Charlie', //
    'Dana', 'Drew', 'Eden', 'Elliot', 'Emery', 'Finley', 'Frankie', 'Gray',
    'Harper', 'Hayden', 'Jamie', 'Jesse', 'Jordan', 'Jules', 'Kai', 'Kim',
    'Lane', 'Lee', 'Logan', 'Marlow', 'Max', 'Morgan', 'Nico', 'Noel',
    'Parker', 'Quinn', 'Reese', 'Remy', 'Riley', 'Robin', 'Rowan', 'Sage',
    'Sam', 'Shay', 'Skyler', 'Taylor', 'Toni', 'Val', 'Wren',
  ];
  static const _lastNames = [
    'Adams', 'Archer', 'Baker', 'Barnes', 'Bennett', 'Brooks', 'Carter', //
    'Clarke', 'Cole', 'Cooper', 'Dean', 'Ellis', 'Fisher', 'Foster', 'Grant',
    'Gray', 'Hall', 'Hayes', 'Hughes', 'Hunt', 'James', 'Keller', 'Lane',
    'Lawson', 'Marsh', 'Mason', 'Miller', 'Moore', 'Morris', 'Nash', 'Owens',
    'Palmer', 'Porter', 'Reed', 'Rhodes', 'Shaw', 'Stone', 'Turner', 'Vance',
    'Walker', 'Ward', 'Webb', 'West', 'Wood', 'Young',
  ];

  /// Creates details of an adult between 21 and 60 years old.
  factory SignUpDetails.random({Random? random, DateTime? now}) {
    final source = random ?? Random.secure();
    final today = now ?? DateTime.now();
    final first = _firstNames[source.nextInt(_firstNames.length)];
    final last = _lastNames[source.nextInt(_lastNames.length)];
    final digits = 1000 + source.nextInt(9000);
    return SignUpDetails(
      firstName: first,
      lastName: last,
      username: '${first.toLowerCase()}${last.toLowerCase()}$digits',
      birthDate: DateTime(
        today.year - 22 - source.nextInt(39),
        1 + source.nextInt(12),
        1 + source.nextInt(28),
      ),
    );
  }

  String get fullName => '$firstName $lastName';
}

/// A random password with every kind of character that is allowed.
String randomPassword({int length = 16, bool symbols = true, Random? random}) {
  final source = random ?? Random.secure();
  final groups = [
    'abcdefghijklmnopqrstuvwxyz',
    'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
    '0123456789',
    if (symbols) r'!@#$%^&*',
  ];
  String pick(String from) => from[source.nextInt(from.length)];

  final all = groups.join();
  final characters = [
    for (final group in groups) pick(group),
    for (var i = groups.length; i < length; i++) pick(all),
  ]..shuffle(source);
  return characters.join();
}

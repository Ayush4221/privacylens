enum Recipient {
  hotel('hotel_checkin', 'Hotel check-in'),
  rental('rental_agreement', 'Rental agreement'),
  loan('loan_application', 'Loan application'),
  job('job_joining', 'Job joining'),
  custom('custom', 'Custom');

  const Recipient(this.code, this.label);
  final String code;
  final String label;
}

enum DecisionLanguage {
  english('en', 'English'),
  marathi('mr', 'मराठी'),
  hindi('hi', 'हिन्दी');

  const DecisionLanguage(this.code, this.label);
  final String code;
  final String label;
}

class Purpose {
  const Purpose(this.recipient, this.language, this.customText);

  final Recipient recipient;
  final DecisionLanguage language;
  final String? customText;
}

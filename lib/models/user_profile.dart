/// The signed-in person's own profile, from /api/profile.
class UserProfile {
  final String? firstName;
  final String? lastName;
  final String? phone;
  final String? email;
  final String? gender; // MALE | FEMALE
  final String? birthDate; // yyyy-MM-dd

  final int? avatarResourceId;

  const UserProfile({
    this.avatarResourceId,
    this.firstName,
    this.lastName,
    this.phone,
    this.email,
    this.gender,
    this.birthDate,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        avatarResourceId: (json['avatarResourceId'] as num?)?.toInt(),
        firstName: json['firstName'] as String?,
        lastName: json['lastName'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        gender: json['gender'] as String?,
        birthDate: json['birthDate'] as String?,
      );

  /// "First Last", or null when neither is set.
  String? get fullName {
    final name = [firstName, lastName]
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .join(' ');
    return name.isEmpty ? null : name;
  }

  Map<String, String> toFields() => {
        'firstName': firstName ?? '',
        'lastName': lastName ?? '',
        'phone': phone ?? '',
        'email': email ?? '',
        'gender': gender ?? '',
        'birthDate': birthDate ?? '',
      };
}

import '../../domain/entities/contact.dart';

class ContactModel extends Contact {
  const ContactModel({
    required super.id,
    required super.firstName,
    required super.lastName,
    required super.email,
    required super.phone,
    super.imageUrl,
    super.address,
    super.syncStatus,
  });

  factory ContactModel.fromJson(Map<String, dynamic> json) {
    final address = json['address'];
    final addressText = address is Map
        ? [address['address'], address['city'], address['state']]
              .where(
                (value) => value != null && value.toString().trim().isNotEmpty,
              )
              .join(', ')
        : '';
    return ContactModel(
      id: json['id']?.toString() ?? '',
      firstName: json['firstName']?.toString() ?? '',
      lastName: json['lastName']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      imageUrl: json['image']?.toString() ?? '',
      address: addressText,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'firstName': firstName,
    'lastName': lastName,
    'email': email,
    'phone': phone,
    'image': imageUrl,
  };
}

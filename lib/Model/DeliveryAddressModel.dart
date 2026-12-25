class DeliveryAddressModel {
  final String id;
  final int userId;
  final String name;
  final double latitude;
  final double longitude;
  final String details;
  final bool isDefault;

  const DeliveryAddressModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.details = '',
    this.isDefault = false,
  });

  DeliveryAddressModel copyWith({
    String? id,
    int? userId,
    String? name,
    double? latitude,
    double? longitude,
    String? details,
    bool? isDefault,
  }) {
    return DeliveryAddressModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      details: details ?? this.details,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  String get displayLine {
    final d = details.trim();
    if (d.isEmpty) return name;
    return '$name — $d';
  }

  factory DeliveryAddressModel.fromJson(Map<String, dynamic> json) {
    return DeliveryAddressModel(
      id: json['id']?.toString() ?? '',
      userId: int.tryParse(json['userId']?.toString() ?? '') ?? 0,
      name: json['name']?.toString() ?? '',
      latitude: double.tryParse(json['latitude']?.toString() ?? '') ?? 0,
      longitude: double.tryParse(json['longitude']?.toString() ?? '') ?? 0,
      details: json['details']?.toString() ?? '',
      isDefault: json['isDefault'] == true ||
          json['isDefault']?.toString().toLowerCase() == 'true',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'details': details,
        'isDefault': isDefault,
      };
}

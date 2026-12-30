class UserModel {
  final String id;
  final String name;
  final String email;
  final int age;
  final String? coupleId;
  // Guardería en Pausa: si un usuario soltero se une al Garabu de otra persona,
  // su mascota personal queda guardada en pausa para poder recuperarla intacta después.
  final String? archivedSoloCoupleId;
  final String? archivedSoloPetId;
  final String? archivedSoloPetName;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.age,
    this.coupleId,
    this.archivedSoloCoupleId,
    this.archivedSoloPetId,
    this.archivedSoloPetName,
    required this.createdAt,
  });

  bool get hasArchivedSoloPet =>
      archivedSoloCoupleId != null && archivedSoloCoupleId!.isNotEmpty;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'age': age,
      'coupleId': coupleId,
      'archivedSoloCoupleId': archivedSoloCoupleId,
      'archivedSoloPetId': archivedSoloPetId,
      'archivedSoloPetName': archivedSoloPetName,
      'createdAt': createdAt.toUtc().toIso8601String(),
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map, String docId) {
    return UserModel(
      id: docId,
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      age: (map['age'] as num?)?.toInt() ?? 18,
      coupleId: map['coupleId'] as String?,
      archivedSoloCoupleId: map['archivedSoloCoupleId'] as String?,
      archivedSoloPetId: map['archivedSoloPetId'] as String?,
      archivedSoloPetName: map['archivedSoloPetName'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now().toUtc()
          : DateTime.now().toUtc(),
    );
  }

  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    int? age,
    String? coupleId,
    bool clearCoupleId = false,
    String? archivedSoloCoupleId,
    String? archivedSoloPetId,
    String? archivedSoloPetName,
    bool clearArchivedSolo = false,
    DateTime? createdAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      age: age ?? this.age,
      coupleId: clearCoupleId ? null : (coupleId ?? this.coupleId),
      archivedSoloCoupleId: clearArchivedSolo
          ? null
          : (archivedSoloCoupleId ?? this.archivedSoloCoupleId),
      archivedSoloPetId: clearArchivedSolo
          ? null
          : (archivedSoloPetId ?? this.archivedSoloPetId),
      archivedSoloPetName: clearArchivedSolo
          ? null
          : (archivedSoloPetName ?? this.archivedSoloPetName),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

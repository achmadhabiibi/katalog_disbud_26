class Event {
  const Event({
    required this.id,
    required this.title,
    required this.date,
    this.location,
    this.imageUrl,
  });

  final String id;
  final String title;
  final DateTime date;
  final String? location;
  final String? imageUrl;

  factory Event.fromJson(Map<String, dynamic> json) {
    return Event(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime(0),
      location: json['location'],
      imageUrl: json['image_url'],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    'location': location,
    'image_url': imageUrl,
  };

  Event copyWith({
    String? id,
    String? title,
    DateTime? date,
    String? location,
    String? imageUrl,
  }) {
    return Event(
      id: id ?? this.id,
      title: title ?? this.title,
      date: date ?? this.date,
      location: location ?? this.location,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }
}

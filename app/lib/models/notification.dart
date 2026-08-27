import 'deal.dart';

class AppAlert {
  const AppAlert({
    required this.id,
    required this.watcherId,
    required this.dealId,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
    this.deal,
  });

  final String id;
  final String watcherId;
  final String dealId;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;
  final Deal? deal;

  factory AppAlert.fromJson(Map<String, dynamic> json) {
    return AppAlert(
      id: json['id'] as String,
      watcherId: json['watcherId'] as String,
      dealId: json['dealId'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      read: json['read'] as bool? ?? false,
      createdAt: DateTime.parse(json['createdAt'] as String),
      deal: json['deal'] == null
          ? null
          : Deal.fromJson(json['deal'] as Map<String, dynamic>),
    );
  }
}

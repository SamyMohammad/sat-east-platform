import 'package:equatable/equatable.dart';

/// A link to another topic: enough to name it and open it.
class TopicLink extends Equatable {
  const TopicLink({
    required this.id,
    required this.title,
    required this.sortLabel,
  });

  final String id;
  final String title;
  final String sortLabel;

  @override
  List<Object?> get props => [id, title, sortLabel];
}

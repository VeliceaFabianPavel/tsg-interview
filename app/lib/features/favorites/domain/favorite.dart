import 'package:flutter/foundation.dart';

import '../../news/domain/story.dart';

/// A story marked as favourite, with a snapshot of its data at the time it
/// was saved (refreshed whenever fresher details are loaded), so the
/// favourites page can be drawn immediately, even offline.
@immutable
class Favorite {
  const Favorite({required this.story, required this.savedAt});

  final Story story;
  final DateTime savedAt;

  int get id => story.id;

  Favorite withStory(Story story) => Favorite(story: story, savedAt: savedAt);

  Map<String, Object?> toJson() => {
    'story': story.toJson(),
    'savedAt': savedAt.toUtc().toIso8601String(),
  };

  static Favorite? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final story = Story.tryFromJson(json['story']);
    final savedAt = json['savedAt'] is String ? DateTime.tryParse(json['savedAt'] as String) : null;
    if (story == null || savedAt == null) return null;
    return Favorite(story: story, savedAt: savedAt.toUtc());
  }

  @override
  bool operator ==(Object other) =>
      other is Favorite && other.story == story && other.savedAt == savedAt;

  @override
  int get hashCode => Object.hash(story, savedAt);
}

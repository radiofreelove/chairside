import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';

/// The two studies on the sample phone.
///
/// Both papers are public on PubMed: the CHALLENGE trial of exercise after
/// colon cancer treatment, and the SCALP trial of scalp cooling. The stories
/// were written by hand and pass the same rules as every daily story.
final List<Story> sampleStudies = List.unmodifiable([
  exerciseColonStory,
  scalpCoolingStory,
]);

/// A question that fits each story, by story id.
///
/// The sample phone shows them as text. It never asks a visitor to type
/// anything about their health.
final Map<String, String> sampleQuestions = Map.unmodifiable({
  exerciseColonStory.id:
      'Is there an exercise program near me for people who finished chemo?',
  scalpCoolingStory.id:
      'Does this clinic offer scalp cooling, and what does it cost?',
});

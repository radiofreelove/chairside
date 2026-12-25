import '../design/app_copy.dart';
import '../model/story.dart';

/// What readers call each model, by the identifier that its host uses.
///
/// A test holds this list to the models in `config/ai_models.json`.
const modelNames = <String, String>{
  'gemini-helium': 'Google Gemini',
  '@cf/meta/llama-4-scout-17b-16e-instruct': 'Llama 4 Scout',
  '@cf/meta/llama-3.3-70b-instruct-fp8-fast': 'Llama 3.3',
  '@cf/mistralai/mistral-small-3.1-24b-instruct': 'Mistral Small 3.1',
  '@cf/openai/gpt-oss-20b': 'OpenAI GPT-OSS 20B',
};

/// The name of the model with [id], such as `Llama 4 Scout`.
///
/// An app in somebody's hands can meet a model that is newer than itself. It
/// then shows the last part of the identifier.
String modelName(String id) => modelNames[id] ?? id.split('/').last;

/// Who drafted a story and what checked it, in one sentence.
String auditLine(AuditStamp audit) => AppCopy.auditStamp(
  drafter: modelName(audit.drafterModel),
  rules: audit.rulesPassed,
  auditors: [for (final id in audit.auditorModels) modelName(id)],
);

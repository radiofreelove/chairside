import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:test/test.dart';

void main() {
  test('a model shows by its name, never by its address', () {
    expect(modelName('gemini-helium'), 'Google Gemini');
    expect(
      modelName('@cf/meta/llama-4-scout-17b-16e-instruct'),
      'Llama 4 Scout',
    );
    expect(
      modelName('@cf/mistralai/mistral-small-3.1-24b-instruct'),
      'Mistral Small 3.1',
    );
    expect(modelName('@cf/openai/gpt-oss-20b'), 'OpenAI GPT-OSS 20B');
  });

  test(
    'a model that is new to this app shows the last part of its address',
    () {
      expect(modelName('@cf/maker/some-model-9'), 'some-model-9');
      expect(modelName('some-model-9'), 'some-model-9');
    },
  );

  test('the audit line names who drafted a story and what checked it', () {
    expect(
      auditLine(sampleEdition.stories.first.audit),
      'Drafted by Google Gemini. Checked by 58 automated checks, Llama 4 '
      'Scout, and Mistral Small 3.1.',
    );
  });
}

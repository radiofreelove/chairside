/// Words that mark an item as being about cancer or its care.
library;

/// Whole-word, case-insensitive cancer vocabulary for broad feeds such as
/// FDA press releases and safety alerts, where most items are about other
/// conditions.
final RegExp oncologyTerms = RegExp(
  r'\b(?:cancers?|tumou?rs?|oncolog\w*|neoplas\w*|malignan\w*|carcinoma\w*|'
  r'adenocarcinoma\w*|leuka?emias?|lymphomas?|myelomas?|melanomas?|'
  r'sarcomas?|gliomas?|glioblastomas?|mesotheliomas?|blastomas?|'
  r'neuroblastomas?|retinoblastomas?|myelodysplastic|myeloproliferative|'
  r'metasta\w*|chemotherap\w*|radiotherap\w*|radiation therapy|'
  r'immunotherap\w*|CAR[ -]T|hematolog\w*|haematolog\w*|'
  r'stem cell transplant\w*|bone marrow transplant\w*|antineoplastic)\b',
  caseSensitive: false,
);

/// Whether [text] mentions cancer or its treatment.
bool mentionsOncology(String text) => oncologyTerms.hasMatch(text);

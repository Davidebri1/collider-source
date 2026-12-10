import 'package:quds_office_engine/quds_office_engine.dart';
import 'package:xml/xml.dart' as x;

/// Puts a `.docx` written by the Office engine into the order the OOXML
/// schema requires.
///
/// The engine's Word writer produces correct *content* but places a few
/// sibling elements in the wrong order, and leaves one required attribute
/// off. Word usually repairs such a file silently, which is exactly why it
/// is worth fixing rather than tolerating: a strict consumer rejects the
/// file, and "opens in Word" should not mean "Word had to repair it first".
///
/// This pass reorders the affected elements in place and adds the missing
/// attribute, so the file the app writes is a file that opens anywhere.
class DocsDocxTidy {
  /// The parts that carry ordered elements.
  static const List<String> _parts = <String>[
    '/word/document.xml',
    '/word/styles.xml',
    '/word/numbering.xml',
    '/word/settings.xml',
  ];

  /// Tidy every part of [package] in place.
  static void tidy(OpcPackage package) {
    for (final String uri in _parts) {
      final PackagePart? part = package.getPart(uri);
      if (part == null) continue;
      final String xml = part.readText();
      final String fixed = tidyXml(xml);
      if (fixed != xml) part.writeText(fixed);
    }
  }

  /// The same work on a standalone XML string.
  static String tidyXml(String xml) {
    final x.XmlDocument parsed;
    try {
      parsed = x.XmlDocument.parse(xml);
    } on Object {
      // A part this pass cannot read is left exactly as it was: a tidy that
      // corrupts a document is worse than a document with a bad element order.
      return xml;
    }

    final List<x.XmlNode> rebuilt = <x.XmlNode>[];
    for (final x.XmlNode node in parsed.children.toList()) {
      rebuilt.add(node is x.XmlElement ? _rebuild(node) : node.copy());
    }
    return x.XmlDocument(rebuilt).toXmlString();
  }

  static x.XmlElement _rebuild(x.XmlElement source) {
    _fixAttributes(source);

    final List<x.XmlNode> children = source.children.toList();
    final List<x.XmlNode> ordered = _order(source.name.local, children);

    final List<x.XmlNode> rebuilt = <x.XmlNode>[];
    for (final x.XmlNode node in ordered) {
      rebuilt.add(node is x.XmlElement ? _rebuild(node) : node.copy());
    }

    // The name is copied: an element adopts its name as a child, so handing
    // it the original would take it away from the element it came from.
    return x.XmlElement(
      source.name.copy(),
      source.attributes.map((x.XmlAttribute a) => a.copy()),
      rebuilt,
      source.isSelfClosing,
    );
  }

  /// `w:pgMar` requires a gutter. Word writes one; the engine does not.
  static void _fixAttributes(x.XmlElement element) {
    if (element.name.local != 'pgMar') return;
    if (element.getAttribute('gutter', namespace: '*') != null) return;
    final String? uri = element.name.namespaceUri;
    if (uri == null || uri.isEmpty) return;
    element.setAttribute('gutter', '0', namespace: uri);
  }

  /// Sorts an element's children into the order the schema demands.
  static List<x.XmlNode> _order(String local, List<x.XmlNode> children) {
    if (children.length < 2) return children;

    final String? first = _firstChild[local];
    if (first != null) {
      final int index = children.indexWhere(
        (x.XmlNode n) => n is x.XmlElement && n.name.local == first,
      );
      if (index <= 0) return children;
      final List<x.XmlNode> out = List<x.XmlNode>.from(children);
      final x.XmlNode moved = out.removeAt(index);
      out.insert(0, moved);
      return out;
    }

    final List<String>? sequence = _sequences[local];
    if (sequence == null) return children;

    // An element the sequence does not name keeps the place of the element
    // before it, so unknown siblings never jump the queue.
    final List<({int key, int index, x.XmlNode node})> keyed =
        <({int key, int index, x.XmlNode node})>[];
    var last = 0;
    for (var i = 0; i < children.length; i++) {
      final x.XmlNode node = children[i];
      final int found = node is x.XmlElement ? sequence.indexOf(node.name.local) : -1;
      if (found >= 0) last = found;
      keyed.add((key: last, index: i, node: node));
    }
    keyed.sort((({int key, int index, x.XmlNode node}) a, ({int key, int index, x.XmlNode node}) b) {
      if (a.key != b.key) return a.key.compareTo(b.key);
      return a.index.compareTo(b.index);
    });
    return keyed.map((({int key, int index, x.XmlNode node}) e) => e.node).toList();
  }

  /// Elements whose properties element has to come first.
  static const Map<String, String> _firstChild = <String, String>{
    'p': 'pPr',
    'r': 'rPr',
    'tr': 'trPr',
    'tc': 'tcPr',
  };

  /// The child order ECMA-376 defines for the elements Writer produces.
  static const Map<String, List<String>> _sequences = <String, List<String>>{
    'pPr': <String>[
      'pStyle', 'keepNext', 'keepLines', 'pageBreakBefore', 'framePr',
      'widowControl', 'numPr', 'suppressLineNumbers', 'pBdr', 'shd', 'tabs',
      'suppressAutoHyphens', 'kinsoku', 'wordWrap', 'overflowPunct',
      'topLinePunct', 'autoSpaceDE', 'autoSpaceDN', 'bidi', 'adjustRightInd',
      'snapToGrid', 'spacing', 'ind', 'contextualSpacing', 'mirrorIndents',
      'suppressOverlap', 'jc', 'textDirection', 'textAlignment',
      'textboxTightWrap', 'outlineLvl', 'divId', 'cnfStyle', 'rPr', 'sectPr',
      'pPrChange',
    ],
    'rPr': <String>[
      'rStyle', 'rFonts', 'b', 'bCs', 'i', 'iCs', 'caps', 'smallCaps',
      'strike', 'dstrike', 'outline', 'shadow', 'emboss', 'imprint',
      'noProof', 'snapToGrid', 'vanish', 'webHidden', 'color', 'spacing', 'w',
      'kern', 'position', 'sz', 'szCs', 'highlight', 'u', 'effect', 'bdr',
      'shd', 'fitText', 'vertAlign', 'rtl', 'cs', 'em', 'lang',
      'eastAsianLayout', 'specVanish', 'oMath', 'rPrChange',
    ],
    'sectPr': <String>[
      'footnotePr', 'endnotePr', 'type', 'pgSz', 'pgMar', 'paperSrc',
      'pgBorders', 'lnNumType', 'pgNumType', 'cols', 'formProt', 'vAlign',
      'noEndnote', 'titlePg', 'textDirection', 'bidi', 'rtlGutter', 'docGrid',
      'printerSettings', 'sectPrChange',
    ],
    'lvl': <String>[
      'start', 'numFmt', 'lvlRestart', 'pStyle', 'isLgl', 'suff', 'lvlText',
      'lvlPicBulletId', 'legacy', 'lvlJc', 'pPr', 'rPr',
    ],
    'numbering': <String>['numPicBullet', 'abstractNum', 'num'],
    'styles': <String>['docDefaults', 'latentStyles', 'style'],
    'style': <String>[
      'name', 'aliases', 'basedOn', 'next', 'link', 'autoRedefine', 'hidden',
      'uiPriority', 'semiHidden', 'unhideWhenUsed', 'qFormat', 'locked',
      'personal', 'personalCompose', 'personalReply', 'rsid', 'pPr', 'rPr',
      'tblPr', 'trPr', 'tcPr', 'tblStylePr',
    ],
    'tcPr': <String>[
      'cnfStyle', 'tcW', 'gridSpan', 'hMerge', 'vMerge', 'tcBorders', 'shd',
      'noWrap', 'tcMar', 'textDirection', 'tcFitText', 'vAlign', 'hideMark',
      'headers', 'cellIns', 'cellDel', 'cellMerge', 'tcPrChange',
    ],
    'trPr': <String>[
      'cnfStyle', 'divId', 'gridBefore', 'gridAfter', 'wBefore', 'wAfter',
      'cantSplit', 'trHeight', 'tblHeader', 'tblCellSpacing', 'jc', 'hidden',
      'ins', 'del', 'trPrChange',
    ],
    'tblPr': <String>[
      'tblStyle', 'tblpPr', 'tblOverlap', 'bidiVisual', 'tblStyleRowBandSize',
      'tblStyleColBandSize', 'tblW', 'jc', 'tblCellSpacing', 'tblInd',
      'tblBorders', 'shd', 'tblLayout', 'tblCellMar', 'tblLook', 'tblCaption',
      'tblDescription', 'tblPrChange',
    ],
    'tbl': <String>[
      'tblPr', 'tblGrid', 'tr', 'customXml', 'sdt', 'bookmarkStart',
      'bookmarkEnd', 'ins', 'del', 'moveFrom', 'moveTo', 'proofErr',
      'permStart', 'permEnd',
    ],
    'settings': <String>[
      'writeProtection', 'view', 'zoom', 'removePersonalInformation',
      'removeDateAndTime', 'doNotDisplayPageBoundaries',
      'displayBackgroundShape', 'printPostScriptOverText',
      'printFractionalCharacterWidth', 'printFormsData', 'embedTrueTypeFonts',
      'embedSystemFonts', 'saveSubsetFonts', 'saveFormsData', 'mirrorMargins',
      'alignBordersAndEdges', 'bordersDoNotSurroundHeader',
      'bordersDoNotSurroundFooter', 'gutterAtTop', 'hideSpellingErrors',
      'hideGrammaticalErrors', 'activeWritingStyle', 'proofState',
      'formsDesign', 'attachedTemplate', 'linkStyles', 'stylePaneFormatFilter',
      'stylePaneSortMethod', 'documentType', 'mailMerge', 'revisionView',
      'trackChanges', 'doNotTrackMoves', 'doNotTrackFormatting',
      'documentProtection', 'autoFormatOverride', 'styleLockTheme',
      'styleLockQFSet', 'defaultTabStop', 'autoHyphenation',
      'consecutiveHyphenLimit', 'hyphenationZone', 'doNotHyphenateCaps',
      'showEnvelope', 'summaryLength', 'clickAndTypeStyle',
      'defaultTableStyle', 'evenAndOddHeaders', 'bookFoldRevPrinting',
      'bookFoldPrinting', 'bookFoldPrintingSheets',
      'drawingGridHorizontalSpacing', 'drawingGridVerticalSpacing',
      'displayHorizontalDrawingGridEvery', 'displayVerticalDrawingGridEvery',
      'doNotUseMarginsForDrawingGridOrigin', 'drawingGridHorizontalOrigin',
      'drawingGridVerticalOrigin', 'doNotShadeFormData', 'noPunctuationKerning',
      'characterSpacingControl', 'printTwoOnOne', 'strictFirstAndLastChars',
      'noLineBreaksAfter', 'noLineBreaksBefore', 'savePreviewPicture',
      'doNotValidateAgainstSchema', 'saveInvalidXml', 'ignoreMixedContent',
      'alwaysShowPlaceholderText', 'doNotDemarcateInvalidXml',
      'saveXmlDataOnly', 'useXSLTWhenSaving', 'saveThroughXslt', 'showXMLTags',
      'alwaysMergeEmptyNamespace', 'updateFields', 'hdrShapeDefaults',
      'footnotePr', 'endnotePr', 'compat', 'docVars', 'rsids', 'mathPr',
      'attachedSchema', 'themeFontLang', 'clrSchemeMapping',
      'doNotIncludeSubdocsInStats', 'doNotAutoCompressPictures', 'forceUpgrade',
      'captions', 'readModeInkLockDown', 'smartTagType', 'schemaLibrary',
      'shapeDefaults', 'doNotEmbedSmartTags', 'decimalSymbol', 'listSeparator',
    ],
  };
}

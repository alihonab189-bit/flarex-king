// generate.js — FLAREX KING Uptodown Launch Kit docx builder
// Recipe: R1 (Pure Paragraph Left) · Palette: DM-1 (Deep Cyan — tech)
// Fonts: Nirmala UI (Bengali complex script, ships with Windows 8+)
// Sections: cover (margin 0, no footer) → front matter (TOC, Roman) → body (Arabic, start 1)

const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell,
  Header, Footer, PageNumber, NumberFormat, AlignmentType, HeadingLevel,
  WidthType, BorderStyle, ShadingType, SectionType, TableOfContents,
  PageBreak, TableLayoutType,
} = require("docx");
const fs = require("fs");
const C = require("./content.js");

// ── Palette DM-1 (design-system.md) ─────────────────────────────
const P = {
  bg: "162235", accent: "37DCF2",
  cover: { titleColor: "FFFFFF", subtitleColor: "B0B8C0", metaColor: "90989F", footerColor: "687078" },
  // Dark-cover → light-table rule: darkened accent for white-page use
  table: { headerBg: "1B6B7A", headerText: "FFFFFF", accentLine: "1B6B7A", innerLine: "C8DDE2", surface: "EDF3F5" },
  h1: "1B6B7A", h2: "0F1B24", body: "000000",
};

// Bengali complex-script font — string form sets ascii/hAnsi/eastAsia/cs
const BENG = "Nirmala UI";

// ── Border constants (allNoBorders MANDATORY on cover tables) ───
const NB = { style: BorderStyle.NONE, size: 0, color: "FFFFFF" };
const noBorders = { top: NB, bottom: NB, left: NB, right: NB };
const allNoBorders = { top: NB, bottom: NB, left: NB, right: NB, insideHorizontal: NB, insideVertical: NB };

// ── calcTitleLayout / splitTitleLines / calcCoverSpacing (design-system.md) ──
function splitTitleLines(title, charsPerLine) {
  if (title.length <= charsPerLine) return [title];
  const breakAfter = new Set([..."\uFF0C\u3002\u3001\uFF1B\uFF1A\uFF01\uFF1F", ..."-_\u2014\u2013\u00B7/", ..." \t"]);
  const lines = [];
  let remaining = title;
  while (remaining.length > charsPerLine) {
    let breakAt = -1;
    for (let i = charsPerLine; i >= Math.floor(charsPerLine * 0.6); i--) {
      if (i < remaining.length && breakAfter.has(remaining[i - 1])) { breakAt = i; break; }
    }
    if (breakAt === -1) {
      const limit = Math.min(remaining.length, Math.ceil(charsPerLine * 1.3));
      for (let i = charsPerLine + 1; i < limit; i++) {
        if (breakAfter.has(remaining[i - 1])) { breakAt = i; break; }
      }
    }
    if (breakAt === -1) breakAt = charsPerLine;
    lines.push(remaining.slice(0, breakAt).trim());
    remaining = remaining.slice(breakAt).trim();
  }
  if (remaining) lines.push(remaining);
  if (lines.length > 1 && lines[lines.length - 1].length <= 2) {
    const last = lines.pop();
    lines[lines.length - 1] += " " + last;
  }
  return lines;
}

function calcTitleLayout(title, maxWidthTwips, preferredPt = 40, minPt = 24) {
  const charWidth = (pt) => pt * 20;
  const charsPerLine = (pt) => Math.floor(maxWidthTwips / charWidth(pt));
  let titlePt = preferredPt, lines;
  while (titlePt >= minPt) {
    const cpl = charsPerLine(titlePt);
    if (cpl < 2) { titlePt -= 2; continue; }
    lines = splitTitleLines(title, cpl);
    if (lines.length <= 3) break;
    titlePt -= 2;
  }
  if (!lines || lines.length > 3) {
    lines = splitTitleLines(title, charsPerLine(minPt));
    titlePt = minPt;
  }
  return { titlePt, titleLines: lines };
}

function calcCoverSpacing(params) {
  const {
    titleLineCount = 1, titlePt = 36, hasSubtitle = false, hasEnglishLabel = false,
    metaLineCount = 0, fixedHeight = 800, pageHeight = 16838, marginTop = 0, marginBottom = 0,
  } = params;
  const SAFETY = 1200;
  const usableHeight = pageHeight - marginTop - marginBottom - SAFETY;
  const titleHeight = titleLineCount * (titlePt * 23 + 200);
  const subtitleHeight = hasSubtitle ? (12 * 23 + 600) : 0;
  const englishLabelHeight = hasEnglishLabel ? (9 * 23 + 600) : 0;
  const metaHeight = metaLineCount * (10 * 23 + 100);
  const implicitParaHeight = 3 * 300;
  const contentHeight = titleHeight + subtitleHeight + englishLabelHeight + metaHeight + fixedHeight + implicitParaHeight;
  const safeRemaining = Math.max(usableHeight - contentHeight, 400);
  const FOOTER_MIN = 800;
  const rawTop = Math.floor(safeRemaining * 0.45);
  const rawBottom = Math.floor(safeRemaining * 0.45);
  const bottomSpacing = Math.max(rawBottom, FOOTER_MIN);
  const topSpacing = Math.max(rawTop - Math.max(0, FOOTER_MIN - rawBottom), 400);
  const midSpacing = Math.max(safeRemaining - topSpacing - bottomSpacing, 0);
  return { topSpacing, midSpacing, bottomSpacing };
}

// ── Recipe R1: Pure Paragraph Cover (Left-Aligned) ──────────────
function buildCoverR1(config) {
  const PC = config.palette;
  const padL = 1200, padR = 800;
  const availableWidth = 11906 - padL - padR - 300;
  const { titlePt, titleLines } = calcTitleLayout(config.title, availableWidth, 40, 24);
  const titleSize = titlePt * 2;
  const spacing = calcCoverSpacing({
    titleLineCount: titleLines.length, titlePt,
    hasSubtitle: !!config.subtitle, hasEnglishLabel: !!config.englishLabel,
    metaLineCount: (config.metaLines || []).length, fixedHeight: 400,
  });
  const accentLeft = { style: BorderStyle.SINGLE, size: 8, color: PC.accent, space: 12 };
  const children = [];

  // 1. dynamic top whitespace
  children.push(new Paragraph({ spacing: { before: spacing.topSpacing } }));

  // 2. English label with accent bottom border
  if (config.englishLabel) {
    children.push(new Paragraph({
      indent: { left: padL, right: padR }, spacing: { after: 500 },
      border: { bottom: { style: BorderStyle.SINGLE, size: 6, color: PC.accent, space: 8 } },
      children: [new TextRun({
        text: config.englishLabel.split("").join("  "), size: 18, color: PC.accent,
        font: { ascii: BENG, eastAsia: BENG, hAnsi: BENG, cs: BENG }, characterSpacing: 40,
      })],
    }));
  }

  // 3. main title (dynamic size + explicit large-font line spacing)
  for (let i = 0; i < titleLines.length; i++) {
    children.push(new Paragraph({
      indent: { left: padL },
      spacing: { after: i < titleLines.length - 1 ? 100 : 300, line: Math.ceil(titlePt * 23), lineRule: "atLeast" },
      children: [new TextRun({
        text: titleLines[i], size: titleSize, bold: true, color: PC.titleColor,
        font: { ascii: BENG, eastAsia: BENG, hAnsi: BENG, cs: BENG },
      })],
    }));
  }

  // 4. subtitle
  if (config.subtitle) {
    children.push(new Paragraph({
      indent: { left: padL }, spacing: { after: 800 },
      children: [new TextRun({
        text: config.subtitle, size: 24, color: PC.subtitleColor,
        font: { ascii: BENG, eastAsia: BENG, hAnsi: BENG, cs: BENG },
      })],
    }));
  }

  // 5. meta lines with left accent border
  for (const line of (config.metaLines || [])) {
    children.push(new Paragraph({
      indent: { left: padL + 200 }, spacing: { after: 80 },
      border: { left: accentLeft },
      children: [new TextRun({
        text: line, size: 24, color: PC.metaColor,
        font: { ascii: BENG, eastAsia: BENG, hAnsi: BENG, cs: BENG },
      })],
    }));
  }

  // 6. dynamic bottom whitespace
  children.push(new Paragraph({ spacing: { before: spacing.bottomSpacing } }));

  // 7. footer with top accent separator
  children.push(new Paragraph({
    indent: { left: padL, right: padR },
    border: { top: { style: BorderStyle.SINGLE, size: 2, color: PC.accent, space: 8 } },
    spacing: { before: 200 },
    children: [
      new TextRun({ text: config.footerLeft || "", size: 16, color: PC.footerColor, font: { ascii: BENG, hAnsi: BENG, cs: BENG } }),
      new TextRun({ text: "                                        " }),
      new TextRun({ text: config.footerRight || "", size: 16, color: PC.footerColor, font: { ascii: BENG, hAnsi: BENG, cs: BENG } }),
    ],
  }));

  // single 16838 exact wrapper — the ONLY table, allNoBorders
  return [new Table({
    width: { size: 100, type: WidthType.PERCENTAGE },
    layout: TableLayoutType.FIXED,
    borders: allNoBorders,
    rows: [new TableRow({
      height: { value: 16838, rule: "exact" },
      children: [new TableCell({
        shading: { type: ShadingType.CLEAR, fill: PC.bg }, borders: noBorders,
        verticalAlign: "top",
        children,
      })],
    })],
  })];
}

// ── Body builders ────────────────────────────────────────────────
const FONT = { ascii: BENG, eastAsia: BENG, hAnsi: BENG, cs: BENG };

function h1(text) {
  return new Paragraph({
    heading: HeadingLevel.HEADING_1,
    spacing: { before: 360, after: 160, line: 312 },
    children: [new TextRun({ text, bold: true, size: 32, color: P.h1, font: FONT })],
  });
}
function h2(text) {
  return new Paragraph({
    heading: HeadingLevel.HEADING_2,
    spacing: { before: 240, after: 120, line: 312 },
    children: [new TextRun({ text, bold: true, size: 28, color: P.h2, font: FONT })],
  });
}
function bodyP(text) {
  return new Paragraph({
    alignment: AlignmentType.JUSTIFIED,
    indent: { firstLine: 480 },
    spacing: { line: 312, after: 120 },
    children: [new TextRun({ text, size: 24, color: P.body, font: FONT })],
  });
}
function noteP(text) {
  return new Paragraph({
    alignment: AlignmentType.LEFT,
    spacing: { line: 312, before: 80, after: 120 },
    children: [new TextRun({ text, size: 21, italics: true, color: "8A4A18", font: FONT })],
  });
}
function boxTitle(text) {
  return new Paragraph({
    keepNext: true,
    spacing: { before: 160, after: 60, line: 312 },
    children: [new TextRun({ text, bold: true, size: 22, color: P.h1, font: FONT })],
  });
}
// copy-paste box: single-cell table, surface fill, accent left bar
function copyBox(lines) {
  const cellChildren = lines.map((l, i) => new Paragraph({
    alignment: AlignmentType.LEFT,
    spacing: { line: 312, after: i < lines.length - 1 ? 60 : 0 },
    children: [new TextRun({ text: l, size: 21, color: P.body, font: FONT })],
  }));
  return new Table({
    width: { size: 100, type: WidthType.PERCENTAGE },
    borders: {
      top: { style: BorderStyle.SINGLE, size: 2, color: P.table.innerLine },
      bottom: { style: BorderStyle.SINGLE, size: 2, color: P.table.innerLine },
      left: { style: BorderStyle.SINGLE, size: 12, color: P.table.accentLine },
      right: { style: BorderStyle.SINGLE, size: 2, color: P.table.innerLine },
      insideHorizontal: NB, insideVertical: NB,
    },
    rows: [new TableRow({
      cantSplit: true,
      children: [new TableCell({
        shading: { type: ShadingType.CLEAR, fill: P.table.surface },
        margins: { top: 120, bottom: 120, left: 220, right: 160 },
        children: cellChildren,
      })],
    })],
  });
}
function dataTable(title, header, widths, rows) {
  const headerRow = new TableRow({
    tableHeader: true, cantSplit: true,
    children: header.map((t, i) => new TableCell({
      shading: { type: ShadingType.CLEAR, fill: P.table.headerBg },
      margins: { top: 80, bottom: 80, left: 120, right: 120 },
      width: { size: widths[i], type: WidthType.PERCENTAGE },
      children: [new Paragraph({
        alignment: AlignmentType.LEFT, spacing: { line: 312 },
        children: [new TextRun({ text: t, bold: true, size: 21, color: P.table.headerText, font: FONT })],
      })],
    })),
  });
  const dataRows = rows.map(r => new TableRow({
    cantSplit: true,
    children: r.map((t, i) => new TableCell({
      shading: { type: ShadingType.CLEAR, fill: "FFFFFF" },
      margins: { top: 80, bottom: 80, left: 120, right: 120 },
      width: { size: widths[i], type: WidthType.PERCENTAGE },
      children: [new Paragraph({
        alignment: AlignmentType.LEFT, spacing: { line: 312 },
        children: [new TextRun({ text: t, size: 21, color: P.body, font: FONT })],
      })],
    })),
  }));
  return [
    new Paragraph({
      keepNext: true, spacing: { before: 160, after: 60, line: 312 },
      children: [new TextRun({ text: title, bold: true, size: 21, color: P.h2, font: FONT })],
    }),
    new Table({
      width: { size: 100, type: WidthType.PERCENTAGE },
      borders: {
        top: { style: BorderStyle.SINGLE, size: 2, color: P.table.accentLine },
        bottom: { style: BorderStyle.SINGLE, size: 2, color: P.table.accentLine },
        left: NB, right: NB,
        insideHorizontal: { style: BorderStyle.SINGLE, size: 1, color: P.table.innerLine },
        insideVertical: NB,
      },
      rows: [headerRow, ...dataRows],
    }),
    new Paragraph({ spacing: { after: 120 }, children: [] }),
  ];
}

// ── Assemble body children from content spec ────────────────────
const bodyChildren = [];
for (const ch of C.chapters) {
  bodyChildren.push(h1(ch.title));
  for (const b of ch.blocks) {
    if (b.t === "p") bodyChildren.push(bodyP(b.x));
    else if (b.t === "h2") bodyChildren.push(h2(b.x));
    else if (b.t === "note") bodyChildren.push(noteP(b.x));
    else if (b.t === "box") { bodyChildren.push(boxTitle(b.title)); bodyChildren.push(copyBox(b.lines)); }
    else if (b.t === "table") bodyChildren.push(...dataTable(b.title, b.header, b.widths, b.rows));
  }
}

// ── Footers / header ─────────────────────────────────────────────
function pageNumFooter() {
  return new Footer({
    children: [new Paragraph({
      alignment: AlignmentType.CENTER,
      spacing: { line: 312 },
      children: [new TextRun({ children: [PageNumber.CURRENT], size: 18, color: "808080", font: FONT })],
    })],
  });
}
const bodyHeader = new Header({
  children: [new Paragraph({
    alignment: AlignmentType.CENTER,
    spacing: { line: 312 },
    children: [new TextRun({ text: C.headerText, size: 18, color: "808080", font: FONT })],
  })],
});

// ── Document ─────────────────────────────────────────────────────
const pgSize = { width: 11906, height: 16838 };
const pgMargin = { top: 1440, bottom: 1440, left: 1701, right: 1417 };

const doc = new Document({
  styles: {
    default: {
      document: {
        run: { font: FONT, size: 24, color: P.body },
        paragraph: { spacing: { line: 312 } },
      },
      heading1: {
        run: { font: FONT, size: 32, bold: true, color: P.h1 },
        paragraph: { spacing: { before: 360, after: 160, line: 312 }, outlineLevel: 0 },
      },
      heading2: {
        run: { font: FONT, size: 28, bold: true, color: P.h2 },
        paragraph: { spacing: { before: 240, after: 120, line: 312 }, outlineLevel: 1 },
      },
    },
  },
  sections: [
    { // Section 1: cover — margin 0, no footer, no pageNumbers
      properties: { page: { size: pgSize, margin: { top: 0, bottom: 0, left: 0, right: 0 } } },
      children: buildCoverR1({
        title: C.cover.title, subtitle: C.cover.subtitle, englishLabel: C.cover.englishLabel,
        metaLines: C.cover.metaLines, footerLeft: C.cover.footerLeft, footerRight: C.cover.footerRight,
        palette: { bg: P.bg, accent: P.accent, ...P.cover },
      }),
    },
    { // Section 2: front matter — TOC, Roman numerals
      properties: {
        type: SectionType.NEXT_PAGE,
        page: { size: pgSize, margin: pgMargin, pageNumbers: { start: 1, formatType: NumberFormat.UPPER_ROMAN } },
      },
      footers: { default: pageNumFooter() },
      children: [
        new Paragraph({ // TOC title — NOT a Heading style (prevents self-indexing)
          alignment: AlignmentType.CENTER,
          spacing: { before: 480, after: 360, line: 480, lineRule: "atLeast" },
          children: [new TextRun({ text: C.tocTitle, bold: true, size: 32, color: P.h2, font: FONT })],
        }),
        new TableOfContents("Table of Contents", { hyperlink: true, headingStyleRange: "1-2" }),
        new Paragraph({
          spacing: { before: 200, line: 312 },
          children: [new TextRun({ text: C.tocHint, italics: true, size: 18, color: "888888", font: FONT })],
        }),
        // NOTE: no trailing PageBreak here — body is a NEXT_PAGE section; adding
        // a PageBreak too would create a double break = blank page (postcheck rule ①).
      ],
    },
    { // Section 3: body — Arabic numerals restart at 1
      properties: {
        type: SectionType.NEXT_PAGE,
        page: { size: pgSize, margin: pgMargin, pageNumbers: { start: 1, formatType: NumberFormat.DECIMAL } },
      },
      headers: { default: bodyHeader },
      footers: { default: pageNumFooter() },
      children: bodyChildren,
    },
  ],
});

const OUT = "/home/z/my-project/download/FLAREX-Uptodown-Launch-Kit.docx";
Packer.toBuffer(doc).then((buf) => {
  fs.writeFileSync(OUT, buf);
  console.log("WROTE", OUT, buf.length, "bytes");
});

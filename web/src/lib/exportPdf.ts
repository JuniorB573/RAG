import { ConversationThread } from "./conversations";
import { AppLang } from "./types";

function cleanPdfChars(input: string): string {
  return input
    .replace(/[’‘]/g, "'")
    .replace(/[“”«»]/g, '"')
    .replace(/[—–]/g, "-")
    .replace(/•/g, "-")
    .replace(/…/g, "...")
    .replace(/œ/g, "oe")
    .replace(/Œ/g, "OE")
    .replace(/€/g, "EUR");
}

function toWinAnsiBytes(str: string): number[] {
  const cleaned = cleanPdfChars(str);
  const bytes: number[] = [];
  for (let i = 0; i < cleaned.length; i += 1) {
    const code = cleaned.charCodeAt(i);
    if (code >= 0x20 && code <= 0xff) {
      bytes.push(code);
    } else if (code === 0x0a || code === 0x0d || code === 0x09) {
      bytes.push(0x20);
    } else {
      bytes.push(0x20);
    }
  }
  return bytes;
}

function escapePdfLiteral(str: string): string {
  const winBytes = toWinAnsiBytes(str);
  let out = "";
  for (const b of winBytes) {
    if (b === 0x28 || b === 0x29 || b === 0x5c) {
      out += `\\${String.fromCharCode(b)}`;
    } else if (b < 0x20 || b > 0x7e) {
      out += `\\${b.toString(8).padStart(3, "0")}`;
    } else {
      out += String.fromCharCode(b);
    }
  }
  return out;
}

function wrapText(text: string, maxChars: number): string[] {
  const lines: string[] = [];
  for (const rawPara of text.split(/\r?\n/)) {
    const para = rawPara.trimEnd();
    if (!para.trim()) {
      lines.push("");
      continue;
    }
    const words = para.split(/\s+/);
    let current = "";
    for (const w of words) {
      if (!current) {
        current = w;
      } else if (current.length + 1 + w.length <= maxChars) {
        current += ` ${w}`;
      } else {
        lines.push(current);
        current = w;
      }
    }
    if (current) lines.push(current);
  }
  return lines;
}

function stripInlineMd(line: string): string {
  return cleanPdfChars(line)
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/\*([^*]+)\*/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1");
}

interface RenderBlock {
  kind: "speaker" | "heading" | "body" | "bullet" | "sources" | "spacer" | "divider";
  text?: string;
  accent?: "user" | "assistant";
  metaRight?: string;
}

function buildBlocks(thread: ConversationThread, lang: AppLang): RenderBlock[] {
  const isEn = lang === "en";
  const blocks: RenderBlock[] = [];

  for (const m of thread.messages) {
    const speaker =
      m.role === "user"
        ? isEn
          ? "USER QUESTION"
          : "QUESTION UTILISATEUR"
        : isEn
          ? "CODENUM BJ - LEGAL ANALYSIS"
          : "CODENUM BJ - ANALYSE JURIDIQUE";
    const timeLabel = m.createdAt
      ? new Date(m.createdAt).toLocaleTimeString(isEn ? "en-US" : "fr-FR", {
          hour: "2-digit",
          minute: "2-digit",
        })
      : "";
    blocks.push({
      kind: "speaker",
      text: speaker,
      accent: m.role,
      metaRight: timeLabel,
    });

    const lines = (m.content || "").split(/\r?\n/);
    for (const raw of lines) {
      const trimmed = raw.trim();
      if (!trimmed) {
        blocks.push({ kind: "spacer" });
        continue;
      }
      if (/^#{1,6}\s+/.test(trimmed)) {
        const title = stripInlineMd(trimmed.replace(/^#{1,6}\s+/, ""));
        blocks.push({ kind: "heading", text: title, accent: m.role });
        continue;
      }
      const isBullet = /^[-*•]\s+/.test(trimmed);
      if (isBullet) {
        const body = stripInlineMd(trimmed.replace(/^[-*•]\s+/, ""));
        const wrapped = wrapText(body, 78);
        wrapped.forEach((w, idx) => {
          blocks.push({
            kind: "bullet",
            text: idx === 0 ? `-  ${w}` : `   ${w}`,
            accent: m.role,
          });
        });
        continue;
      }
      const plain = stripInlineMd(trimmed);
      for (const w of wrapText(plain, 82)) {
        blocks.push({ kind: "body", text: w, accent: m.role });
      }
    }

    if (m.sources && m.sources.length > 0) {
      const labels = m.sources.map((s) => cleanPdfChars(s.label)).join("  |  ");
      const wrappedSrc = wrapText(
        `${isEn ? "Legal sources" : "Sources juridiques"} : ${labels}`,
        78
      );
      for (const w of wrappedSrc) {
        blocks.push({ kind: "sources", text: w });
      }
    }
    blocks.push({ kind: "divider" });
  }

  return blocks;
}

export function exportThreadAsPdf(
  thread: ConversationThread,
  userName: string,
  lang: AppLang
) {
  const isEn = lang === "en";
  const pageWidth = 595;
  const pageHeight = 842;
  const marginX = 46;
  const contentWidth = pageWidth - marginX * 2;
  const bottomY = 58;

  const pages: string[][] = [];
  let cmds: string[] = [];
  let y = 780;

  const drawFirstPageHeader = () => {
    // Deep emerald executive banner
    cmds.push(`0.043 0.431 0.310 rg 0 742 ${pageWidth} 100 re f`);
    cmds.push(`0.063 0.725 0.506 rg 0 738 ${pageWidth} 4 re f`);

    // Brand & subtitle
    cmds.push(
      `1 1 1 rg BT /F2 20 Tf ${marginX} 802 Td (${escapePdfLiteral("CodeNum BJ")}) Tj ET`
    );
    cmds.push(
      `0.82 0.96 0.90 rg BT /F1 9.5 Tf ${marginX} 783 Td (${escapePdfLiteral(
        isEn
          ? "Benin Digital & Penal Law AI Assistant - Official Conversation Brief"
          : "Assistant Juridique IA (Droit du Numerique & Code Penal du Benin) - Compte Rendu"
      )}) Tj ET`
    );
    const dateStr = new Date(thread.updatedAt || Date.now()).toLocaleString(
      isEn ? "en-US" : "fr-FR"
    );
    cmds.push(
      `0.90 0.98 0.94 rg BT /F1 8.5 Tf ${marginX} 760 Td (${escapePdfLiteral(
        `${isEn ? "Prepared for" : "Etabli pour"} : ${userName || "Utilisateur"}   |   ${dateStr}`
      )}) Tj ET`
    );

    // Subject / title box
    cmds.push(`0.965 0.969 0.961 rg ${marginX} 682 ${contentWidth} 42 re f`);
    cmds.push(`0.043 0.431 0.310 rg ${marginX} 682 4 42 re f`);
    cmds.push(
      `0.40 0.44 0.48 rg BT /F2 8 Tf ${marginX + 12} 710 Td (${escapePdfLiteral(
        isEn ? "SUBJECT / CONVERSATION" : "OBJET DE LA DISCUSSION"
      )}) Tj ET`
    );
    const titleLines = wrapText(cleanPdfChars(thread.title || "CodeNum BJ"), 68);
    cmds.push(
      `0.10 0.12 0.14 rg BT /F2 11.5 Tf ${marginX + 12} 693 Td (${escapePdfLiteral(
        titleLines[0] || "CodeNum BJ"
      )}) Tj ET`
    );
    y = 662;
  };

  const drawContinuationHeader = () => {
    cmds.push(`0.043 0.431 0.310 rg ${marginX} 806 ${contentWidth} 1 re f`);
    cmds.push(
      `0.40 0.44 0.48 rg BT /F2 8.5 Tf ${marginX} 814 Td (${escapePdfLiteral(
        `CodeNum BJ  -  ${cleanPdfChars(thread.title || "").slice(0, 62)}`
      )}) Tj ET`
    );
    y = 786;
  };

  const startNewPage = (first: boolean) => {
    if (cmds.length > 0) pages.push(cmds);
    cmds = [];
    if (first) drawFirstPageHeader();
    else drawContinuationHeader();
  };

  startNewPage(true);

  const blocks = buildBlocks(thread, lang);
  for (const blk of blocks) {
    if (blk.kind === "spacer") {
      y -= 5;
      continue;
    }
    if (blk.kind === "divider") {
      if (y - 14 < bottomY) startNewPage(false);
      cmds.push(`0.88 0.89 0.86 rg ${marginX} ${(y - 4).toFixed(1)} ${contentWidth} 0.7 re f`);
      y -= 14;
      continue;
    }
    if (blk.kind === "speaker") {
      if (y - 26 < bottomY) startNewPage(false);
      y -= 4;
      const isUser = blk.accent === "user";
      const badgeColor = isUser ? "0.008 0.518 0.780" : "0.043 0.431 0.310";
      cmds.push(`${badgeColor} rg ${marginX} ${(y - 3).toFixed(1)} 3 13 re f`);
      cmds.push(
        `${badgeColor} rg BT /F2 9 Tf ${marginX + 9} ${y.toFixed(1)} Td (${escapePdfLiteral(
          blk.text || ""
        )}) Tj ET`
      );
      if (blk.metaRight) {
        cmds.push(
          `0.48 0.52 0.56 rg BT /F1 8 Tf ${pageWidth - marginX - 34} ${y.toFixed(
            1
          )} Td (${escapePdfLiteral(blk.metaRight)}) Tj ET`
        );
      }
      y -= 16;
      continue;
    }
    if (blk.kind === "heading") {
      if (y - 20 < bottomY) startNewPage(false);
      y -= 4;
      cmds.push(
        `0.043 0.431 0.310 rg BT /F2 10.5 Tf ${marginX + 10} ${y.toFixed(1)} Td (${escapePdfLiteral(
          blk.text || ""
        )}) Tj ET`
      );
      y -= 15;
      continue;
    }
    if (blk.kind === "sources") {
      if (y - 16 < bottomY) startNewPage(false);
      cmds.push(`0.925 0.976 0.955 rg ${marginX + 8} ${(y - 4).toFixed(1)} ${contentWidth - 8} 14 re f`);
      cmds.push(
        `0.035 0.350 0.250 rg BT /F3 8.5 Tf ${marginX + 14} ${y.toFixed(1)} Td (${escapePdfLiteral(
          blk.text || ""
        )}) Tj ET`
      );
      y -= 14;
      continue;
    }

    const lineHeight = 13.8;
    if (y - lineHeight < bottomY) startNewPage(false);
    const leftX = blk.kind === "bullet" ? marginX + 14 : marginX + 10;
    const accent = blk.accent === "user" ? "0.14 0.16 0.18" : "0.16 0.18 0.20";
    cmds.push(
      `${accent} rg BT /F1 9.8 Tf ${leftX} ${y.toFixed(1)} Td (${escapePdfLiteral(
        blk.text || ""
      )}) Tj ET`
    );
    y -= lineHeight;
  }

  if (cmds.length > 0 || pages.length === 0) {
    pages.push(cmds);
  }

  // Add uniform footer with disclaimer & page numbers
  const totalPages = pages.length;
  const footerDisclaimer = isEn
    ? "General legal information only - does not replace a licensed legal professional."
    : "Information juridique generale uniquement - ne remplace pas l'avis d'un professionnel du droit.";
  pages.forEach((pageCmds, i) => {
    pageCmds.push(`0.86 0.88 0.85 rg ${marginX} 42 ${contentWidth} 0.6 re f`);
    pageCmds.push(
      `0.45 0.48 0.52 rg BT /F3 7.8 Tf ${marginX} 29 Td (${escapePdfLiteral(
        footerDisclaimer
      )}) Tj ET`
    );
    pageCmds.push(
      `0.30 0.34 0.38 rg BT /F2 8 Tf ${pageWidth - marginX - 50} 29 Td (${escapePdfLiteral(
        `Page ${i + 1} / ${totalPages}`
      )}) Tj ET`
    );
  });

  // Assemble PDF objects
  const objects: string[] = [];
  const addObj = (body: string) => {
    objects.push(body);
    return objects.length;
  };

  const catalogId = addObj("");
  const pagesId = addObj("");
  const fontRegularId = addObj(
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"
  );
  const fontBoldId = addObj(
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>"
  );
  const fontItalicId = addObj(
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Oblique /Encoding /WinAnsiEncoding >>"
  );

  const pageIds: number[] = [];
  for (const pageCmds of pages) {
    const stream = pageCmds.join("\n");
    const contentId = addObj(`<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`);
    const pageId = addObj(
      `<< /Type /Page /Parent ${pagesId} 0 R /MediaBox [0 0 ${pageWidth} ${pageHeight}] /Resources << /Font << /F1 ${fontRegularId} 0 R /F2 ${fontBoldId} 0 R /F3 ${fontItalicId} 0 R >> >> /Contents ${contentId} 0 R >>`
    );
    pageIds.push(pageId);
  }

  objects[catalogId - 1] = `<< /Type /Catalog /Pages ${pagesId} 0 R >>`;
  objects[pagesId - 1] = `<< /Type /Pages /Kids [${pageIds
    .map((id) => `${id} 0 R`)
    .join(" ")}] /Count ${pageIds.length} >>`;

  let pdf = "%PDF-1.4\n";
  const offsets: number[] = [];
  for (let i = 0; i < objects.length; i += 1) {
    offsets.push(pdf.length);
    pdf += `${i + 1} 0 obj\n${objects[i]}\nendobj\n`;
  }
  const xrefPos = pdf.length;
  pdf += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  for (const off of offsets) {
    pdf += `${String(off).padStart(10, "0")} 00000 n \n`;
  }
  pdf += `trailer\n<< /Size ${objects.length + 1} /Root ${catalogId} 0 R >>\nstartxref\n${xrefPos}\n%%EOF`;

  const rawBytes = new Uint8Array(pdf.length);
  for (let i = 0; i < pdf.length; i += 1) {
    rawBytes[i] = pdf.charCodeAt(i) & 0xff;
  }

  const blob = new Blob([rawBytes], { type: "application/pdf" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  const safeSlug = (thread.title || "discussion")
    .toLowerCase()
    .replace(/[^a-z0-9]+/gi, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 40);
  a.href = url;
  a.download = `codenumbj-${safeSlug || "discussion"}.pdf`;
  a.click();
  URL.revokeObjectURL(url);
}

import { ConversationThread } from "./conversations";
import { AppLang } from "./types";

function stripMarkdownForPdf(md: string): string {
  return md
    .replace(/^#{1,6}\s+/gm, "")
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/\*([^*]+)\*/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/^\s*[-*]\s+/gm, "- ")
    .replace(/[•]/g, "-")
    .replace(/[’‘]/g, "'")
    .replace(/[“”«»]/g, '"')
    .replace(/[—–]/g, "-")
    .replace(/…/g, "...");
}

function toWinAnsiBytes(str: string): number[] {
  const bytes: number[] = [];
  for (let i = 0; i < str.length; i += 1) {
    const code = str.charCodeAt(i);
    if (code >= 0x20 && code <= 0xff) {
      bytes.push(code);
    } else if (code === 0x0a || code === 0x0d || code === 0x09) {
      bytes.push(0x20);
    } else {
      bytes.push(0x3f); // '?'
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

interface PdfLine {
  text: string;
  bold?: boolean;
  size?: number;
  spaceBefore?: number;
}

export function exportThreadAsPdf(
  thread: ConversationThread,
  userName: string,
  lang: AppLang
) {
  const rows: PdfLine[] = [];
  rows.push({ text: "CodeNum BJ", bold: true, size: 16 });
  rows.push({
    text:
      lang === "en"
        ? `Benin Digital Law AI Assistant - Exported conversation`
        : `Assistant juridique du Bénin - Discussion exportée`,
    size: 10,
  });
  rows.push({ text: `${thread.title}`, bold: true, size: 13, spaceBefore: 8 });
  rows.push({
    text: `${userName} | ${new Date(thread.updatedAt || Date.now()).toLocaleString(
      lang === "en" ? "en-US" : "fr-FR"
    )}`,
    size: 9,
    spaceBefore: 2,
  });
  rows.push({ text: "--------------------------------------------------------------------------------", size: 9, spaceBefore: 4 });

  for (const m of thread.messages) {
    const speaker = m.role === "user" ? (lang === "en" ? "You" : "Vous") : "CodeNum BJ";
    rows.push({ text: speaker, bold: true, size: 11, spaceBefore: 10 });
    const clean = stripMarkdownForPdf(m.content || "");
    for (const wrapped of wrapText(clean, 86)) {
      rows.push({ text: wrapped, size: 10 });
    }
    if (m.sources && m.sources.length > 0) {
      const cites = m.sources.map((s) => s.label).join(" | ");
      rows.push({
        text: `${lang === "en" ? "Sources" : "Sources"} : ${cites}`,
        size: 9,
        spaceBefore: 3,
      });
    }
  }

  // Paginate onto A4 (595 x 842 pt)
  const pageHeight = 842;
  const topY = 795;
  const bottomY = 55;
  const pages: string[][] = [];
  let currentCmds: string[] = [];
  let y = topY;

  const flushPage = () => {
    if (currentCmds.length > 0) {
      pages.push(currentCmds);
      currentCmds = [];
    }
    y = topY;
  };

  for (const row of rows) {
    const size = row.size ?? 10;
    const step = size * 1.42 + (row.spaceBefore ?? 0);
    if (y - step < bottomY) {
      flushPage();
    }
    y -= row.spaceBefore ?? 0;
    if (row.text) {
      const font = row.bold ? "/F2" : "/F1";
      currentCmds.push(`BT ${font} ${size} Tf 50 ${y.toFixed(1)} Td (${escapePdfLiteral(row.text)}) Tj ET`);
    }
    y -= size * 1.42;
  }
  if (currentCmds.length > 0 || pages.length === 0) {
    pages.push(currentCmds);
  }

  // Assemble PDF objects
  const objects: string[] = [];
  const addObj = (body: string) => {
    objects.push(body);
    return objects.length;
  };

  const catalogId = addObj(""); // 1
  const pagesId = addObj(""); // 2
  const fontRegularId = addObj(
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"
  ); // 3
  const fontBoldId = addObj(
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>"
  ); // 4

  const pageIds: number[] = [];
  for (const cmds of pages) {
    const stream = cmds.join("\n");
    const contentId = addObj(`<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`);
    const pageId = addObj(
      `<< /Type /Page /Parent ${pagesId} 0 R /MediaBox [0 0 595 ${pageHeight}] /Resources << /Font << /F1 ${fontRegularId} 0 R /F2 ${fontBoldId} 0 R >> >> /Contents ${contentId} 0 R >>`
    );
    pageIds.push(pageId);
  }

  objects[catalogId - 1] = `<< /Type /Catalog /Pages ${pagesId} 0 R >>`;
  objects[pagesId - 1] = `<< /Type /Pages /Kids [${pageIds.map((id) => `${id} 0 R`).join(" ")}] /Count ${pageIds.length} >>`;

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

  // Encode single-byte ASCII/WinAnsi stream directly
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

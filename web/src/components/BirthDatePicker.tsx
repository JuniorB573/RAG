"use client";

import React, { useMemo } from "react";
import { AppLang } from "@/lib/types";

const MONTHS_FR = [
  "Janvier",
  "Février",
  "Mars",
  "Avril",
  "Mai",
  "Juin",
  "Juillet",
  "Août",
  "Septembre",
  "Octobre",
  "Novembre",
  "Décembre",
];

const MONTHS_EN = [
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
];

interface BirthDatePickerProps {
  value: string; // YYYY-MM-DD or ""
  onChange: (isoDate: string) => void;
  lang: AppLang;
  className?: string;
  darkMode?: boolean;
}

export default function BirthDatePicker({
  value,
  onChange,
  lang,
  className = "",
  darkMode = true,
}: BirthDatePickerProps) {
  const parts = useMemo(() => {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec((value || "").trim());
    if (!m) return { year: "", month: "", day: "" };
    return { year: m[1], month: m[2], day: m[3] };
  }, [value]);

  const currentYear = new Date().getFullYear();
  const years = useMemo(() => {
    const list: string[] = [];
    for (let y = currentYear; y >= 1920; y -= 1) {
      list.push(String(y));
    }
    return list;
  }, [currentYear]);

  const maxDay = useMemo(() => {
    const y = parseInt(parts.year || "2000", 10);
    const mo = parseInt(parts.month || "1", 10);
    return new Date(y, mo, 0).getDate();
  }, [parts.year, parts.month]);

  const days = useMemo(() => {
    const list: string[] = [];
    for (let d = 1; d <= maxDay; d += 1) {
      list.push(String(d).padStart(2, "0"));
    }
    return list;
  }, [maxDay]);

  const months = lang === "en" ? MONTHS_EN : MONTHS_FR;

  const updatePart = (field: "year" | "month" | "day", val: string) => {
    const next = { ...parts, [field]: val };
    if (next.year && next.month && next.day) {
      const y = parseInt(next.year, 10);
      const mo = parseInt(next.month, 10);
      const limit = new Date(y, mo, 0).getDate();
      const clampedDay = Math.min(parseInt(next.day, 10), limit);
      onChange(`${next.year}-${next.month}-${String(clampedDay).padStart(2, "0")}`);
    } else if (!next.year && !next.month && !next.day) {
      onChange("");
    } else {
      // Partial selection: store partial or keep complete once all 3 filled
      const y = next.year || String(currentYear - 20);
      const mo = next.month || "01";
      const d = next.day || "01";
      const limit = new Date(parseInt(y, 10), parseInt(mo, 10), 0).getDate();
      const clampedDay = Math.min(parseInt(d, 10), limit);
      onChange(`${y}-${mo}-${String(clampedDay).padStart(2, "0")}`);
    }
  };

  const selectCls = `w-full min-w-0 border rounded-xl px-2 py-2.5 text-xs sm:text-sm focus:outline-none focus:border-[#0B6E4F] ${className}`;
  const optionCls = darkMode
    ? "bg-[#1A1A18] text-[#ECECEC]"
    : "bg-white text-[#1F1E1B]";
  const selectStyle = { colorScheme: darkMode ? ("dark" as const) : ("light" as const) };

  const daySelect = (
    <select
      aria-label={lang === "en" ? "Day" : "Jour"}
      value={parts.day}
      onChange={(e) => updatePart("day", e.target.value)}
      required
      style={selectStyle}
      className={selectCls}
    >
      <option value="" className={optionCls}>
        {lang === "en" ? "Day" : "Jour"}
      </option>
      {days.map((d) => (
        <option key={d} value={d} className={optionCls}>
          {parseInt(d, 10)}
        </option>
      ))}
    </select>
  );

  const monthSelect = (
    <select
      aria-label={lang === "en" ? "Month" : "Mois"}
      value={parts.month}
      onChange={(e) => updatePart("month", e.target.value)}
      required
      style={selectStyle}
      className={selectCls}
    >
      <option value="" className={optionCls}>
        {lang === "en" ? "Month" : "Mois"}
      </option>
      {months.map((label, idx) => {
        const val = String(idx + 1).padStart(2, "0");
        return (
          <option key={val} value={val} className={optionCls}>
            {label}
          </option>
        );
      })}
    </select>
  );

  const yearSelect = (
    <select
      aria-label={lang === "en" ? "Year" : "Année"}
      value={parts.year}
      onChange={(e) => updatePart("year", e.target.value)}
      required
      style={selectStyle}
      className={selectCls}
    >
      <option value="" className={optionCls}>
        {lang === "en" ? "Year" : "Année"}
      </option>
      {years.map((y) => (
        <option key={y} value={y} className={optionCls}>
          {y}
        </option>
      ))}
    </select>
  );

  return (
    <div
      className={`grid gap-1.5 sm:gap-2 ${
        lang === "en" ? "grid-cols-[1.35fr_0.95fr_1.1fr]" : "grid-cols-[0.95fr_1.35fr_1.1fr]"
      }`}
    >
      {lang === "en" ? (
        <>
          {monthSelect}
          {daySelect}
          {yearSelect}
        </>
      ) : (
        <>
          {daySelect}
          {monthSelect}
          {yearSelect}
        </>
      )}
    </div>
  );
}

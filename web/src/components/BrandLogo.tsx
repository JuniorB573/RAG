import React from "react";

export default function BrandLogo({ className = "w-9 h-9" }: { className?: string }) {
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 256 256"
      className={className}
      aria-label="Logo CodeNum BJ"
    >
      <defs>
        <linearGradient id="cbBlue" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stopColor="#0284C7" />
          <stop offset="100%" stopColor="#0B5ED7" />
        </linearGradient>
        <linearGradient id="cbGreen" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stopColor="#10B981" />
          <stop offset="100%" stopColor="#047857" />
        </linearGradient>
      </defs>
      <rect width="256" height="256" rx="56" fill="#FFFFFF" />
      <g>
        {[0, 90, 180, 270].map((deg, idx) => (
          <path
            key={deg}
            transform={`rotate(${deg} 128 128)`}
            d="M128 52 C160 52, 188 76, 200 108 C174 96, 152 100, 140 116 C142 92, 134 72, 128 52 Z"
            fill={idx % 2 === 0 ? "url(#cbGreen)" : "url(#cbBlue)"}
          />
        ))}
      </g>
      <circle cx="128" cy="128" r="32" fill="#FFFFFF" stroke="#0284C7" strokeWidth="5" />
      <text
        x="128"
        y="139"
        textAnchor="middle"
        fontFamily="system-ui, -apple-system, sans-serif"
        fontSize="32"
        fontWeight="800"
        fill="#0B5ED7"
      >
        C
      </text>
      <text
        x="128"
        y="39"
        textAnchor="middle"
        fontFamily="system-ui, -apple-system, sans-serif"
        fontSize="24"
        fontWeight="800"
        fill="#047857"
      >
        G
      </text>
      <text
        x="220"
        y="136"
        textAnchor="middle"
        fontFamily="system-ui, -apple-system, sans-serif"
        fontSize="24"
        fontWeight="800"
        fill="#0B5ED7"
      >
        A
      </text>
      <text
        x="128"
        y="232"
        textAnchor="middle"
        fontFamily="system-ui, -apple-system, sans-serif"
        fontSize="24"
        fontWeight="800"
        fill="#047857"
      >
        D
      </text>
      <text
        x="36"
        y="136"
        textAnchor="middle"
        fontFamily="system-ui, -apple-system, sans-serif"
        fontSize="24"
        fontWeight="800"
        fill="#047857"
      >
        O
      </text>
    </svg>
  );
}

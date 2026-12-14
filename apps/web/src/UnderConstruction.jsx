// Pagina provvisoria della radice del sito: «Under construction», con un
// minatore che scava e trova un diamante. Il sito di prova sta su /test.
const UnderConstruction = () => (
    <main style={{ minHeight: '100vh', margin: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 24, background: 'linear-gradient(#131A33 0%, #1A2D52 100%)', color: '#fff', padding: 24, boxSizing: 'border-box' }}>
        <style>{`
            @keyframes uc-swing { 0%,100% { transform: rotate(-35deg); } 45% { transform: rotate(25deg); } 55% { transform: rotate(25deg); } }
            @keyframes uc-body { 0%,100% { transform: translateY(0); } 50% { transform: translateY(2px); } }
            @keyframes uc-dirt { 0% { transform: translate(0,0); opacity: 0; } 45% { opacity: 0; } 55% { opacity: 1; } 100% { transform: translate(var(--dx), var(--dy)); opacity: 0; } }
            @keyframes uc-spark { 0%,100% { transform: scale(0.2); opacity: 0; } 50% { transform: scale(1); opacity: 1; } }
            @keyframes uc-glow { 0%,100% { opacity: 0.25; } 50% { opacity: 0.8; } }
            @keyframes uc-dots { 0% { content: ''; } 33% { content: '.'; } 66% { content: '..'; } 100% { content: '...'; } }
            .uc-pick { transform-origin: 190px 150px; animation: uc-swing 1.6s ease-in-out infinite; }
            .uc-body { animation: uc-body 1.6s ease-in-out infinite; }
            .uc-dirt { animation: uc-dirt 1.6s ease-out infinite; }
            .uc-spark { transform-box: fill-box; transform-origin: center; animation: uc-spark 1.8s ease-in-out infinite; }
            .uc-glow { animation: uc-glow 1.8s ease-in-out infinite; }
            .uc-dots::after { content: ''; animation: uc-dots 1.6s steps(1) infinite; }
            @media (prefers-reduced-motion: reduce) { .uc-pick, .uc-body, .uc-dirt, .uc-spark, .uc-glow, .uc-dots::after { animation: none; } }
        `}</style>

        <svg viewBox="0 0 400 260" width="100%" style={{ maxWidth: 520 }} role="img" aria-label="Un minatore scava e trova un diamante">
            {/* cielo e stelle */}
            <circle cx="60" cy="40" r="1.6" fill="#fff" opacity=".7" /><circle cx="330" cy="30" r="1.4" fill="#fff" opacity=".6" />
            <circle cx="250" cy="60" r="1.2" fill="#fff" opacity=".5" /><circle cx="110" cy="85" r="1.2" fill="#fff" opacity=".5" />
            {/* terreno a strati */}
            <rect x="0" y="170" width="400" height="90" fill="#3b2a20" />
            <rect x="0" y="205" width="400" height="55" fill="#2e2019" />
            <rect x="0" y="232" width="400" height="28" fill="#241812" />
            <path d="M0 170 Q60 162 120 170 T240 170 T400 168 V176 H0 Z" fill="#5a8a4a" />
            {/* buca */}
            <ellipse cx="270" cy="178" rx="52" ry="9" fill="#1c120d" />
            <path d="M222 178 Q270 232 318 178 Z" fill="#1c120d" />
            {/* diamante */}
            <ellipse className="uc-glow" cx="270" cy="206" rx="26" ry="14" fill="#7fe3ff" />
            <g>
                <polygon points="270,192 288,202 270,224 252,202" fill="#9be8ff" />
                <polygon points="270,192 288,202 270,202 " fill="#d6f6ff" />
                <polygon points="252,202 270,202 270,224" fill="#52c7ee" />
                <polygon points="270,202 288,202 270,224" fill="#7fdcf7" />
            </g>
            {/* scintille */}
            <g fill="#fff">
                <path className="uc-spark" d="M246 190 l2 6 6 2 -6 2 -2 6 -2 -6 -6 -2 6 -2z" />
                <path className="uc-spark" style={{ animationDelay: '.6s' }} d="M296 186 l2 6 6 2 -6 2 -2 6 -2 -6 -6 -2 6 -2z" />
                <path className="uc-spark" style={{ animationDelay: '1.2s' }} d="M270 170 l1.6 5 5 1.6 -5 1.6 -1.6 5 -1.6 -5 -5 -1.6 5 -1.6z" />
            </g>
            {/* zolle di terra */}
            <g fill="#6b4a36">
                <circle className="uc-dirt" style={{ '--dx': '-26px', '--dy': '-48px' }} cx="235" cy="176" r="3" />
                <circle className="uc-dirt" style={{ '--dx': '-8px', '--dy': '-58px', animationDelay: '.1s' }} cx="240" cy="176" r="2.4" />
                <circle className="uc-dirt" style={{ '--dx': '14px', '--dy': '-52px', animationDelay: '.05s' }} cx="246" cy="176" r="2.8" />
            </g>
            {/* minatore */}
            <g className="uc-body">
                {/* gambe */}
                <rect x="170" y="146" width="9" height="26" rx="3" fill="#2f3f6e" /><rect x="183" y="146" width="9" height="26" rx="3" fill="#2f3f6e" />
                <rect x="167" y="168" width="14" height="6" rx="2" fill="#1b1b1b" /><rect x="182" y="168" width="14" height="6" rx="2" fill="#1b1b1b" />
                {/* busto */}
                <rect x="166" y="112" width="30" height="38" rx="9" fill="#e8b59c" />
                <rect x="166" y="126" width="30" height="24" rx="6" fill="#c9582f" />
                {/* testa */}
                <circle cx="181" cy="98" r="14" fill="#f2c9ae" />
                <circle cx="176" cy="97" r="1.6" fill="#222" /><circle cx="186" cy="97" r="1.6" fill="#222" />
                <path d="M176 104 Q181 108 186 104" stroke="#222" strokeWidth="1.5" fill="none" strokeLinecap="round" />
                {/* elmetto con lampada */}
                <path d="M165 94 Q181 72 197 94 Z" fill="#f5b50a" />
                <rect x="163" y="92" width="36" height="4" rx="2" fill="#d99a00" />
                <circle cx="181" cy="82" r="3.4" fill="#fff6c2" />
                <polygon points="181,82 232,64 232,100" fill="#fff6c2" opacity=".14" />
                {/* braccio e piccone */}
                <g className="uc-pick">
                    <rect x="188" y="112" width="8" height="30" rx="4" fill="#f2c9ae" />
                    <rect x="188" y="140" width="5" height="64" rx="2.5" fill="#8a5a2b" />
                    <path d="M170 196 Q190 182 214 196 L210 201 Q190 190 174 202 Z" fill="#8d95a3" />
                </g>
            </g>
        </svg>

        <h1 style={{ margin: 0, fontFamily: 'Georgia, "Times New Roman", serif', fontWeight: 400, fontSize: 'clamp(28px, 6vw, 44px)', letterSpacing: '.02em' }}>
            Under construction<span className="uc-dots" />
        </h1>
    </main>
);

export default UnderConstruction;

/* Infinite-resolution pure-vector SVG QR card backgrounds (1B Studio, 2A Neutral 60-30-10,
   3A Terracotta, 4B Coral) + symmetrical geometric hero banner SVGs, matching Flutter Canvas 1:1. */
(function (global) {
    'use strict';

    const PACKS = {
        studio: {
            id: 'studio',
            name: 'الفيروزي',
            dotColor: '#0B6B70',
            qrEye: '#0B5B61',
            qrData: '#0B2224',
            heroAccent1: '#2EDBD0',
            heroAccent2: '#F0B94E',
            swatches: ['#0B6B70', '#2EDBD0', '#F0B94E']
        },
        coastal: {
            id: 'coastal',
            name: 'المحايد',
            dotColor: '#0E3847',
            qrEye: '#0E3847',
            qrData: '#12232C',
            heroAccent1: '#F5C84B',
            heroAccent2: '#F7CAD3',
            swatches: ['#0E3847', '#F5C84B', '#F7CAD3']
        },
        coral: {
            id: 'coral',
            name: 'المرجاني',
            dotColor: '#D6505D',
            qrEye: '#4A2B18',
            qrData: '#2D1715',
            heroAccent1: '#F7C84E',
            heroAccent2: '#FBE5DE',
            swatches: ['#D6505D', '#F7C84E', '#4A2B18']
        },
        terracotta: {
            id: 'terracotta',
            name: 'التراكوتا',
            dotColor: '#D67F4E',
            qrEye: '#5C3E2B',
            qrData: '#241A15',
            heroAccent1: '#CC7342',
            heroAccent2: '#F4CEB0',
            swatches: ['#5C3E2B', '#D67F4E', '#F8D8C1']
        }
    };

    const SEQ_KEY = 'barcode_qr_card_seq';
    const assignedVariants = {};

    function normalizePack(pack) {
        return PACKS[pack] ? pack : 'studio';
    }

    // Sequential non-repeating cycle (0 -> 1 -> 2 -> 3 -> 0...) so no background
    // repeats until all 4 variants have been shown across all themes.
    function pickVariant(sessionId, token) {
        const key = `${sessionId || 0}:${token || ''}`;
        if (Object.prototype.hasOwnProperty.call(assignedVariants, key)) {
            return assignedVariants[key];
        }
        let cursor = 0;
        try {
            const stored = parseInt(localStorage.getItem(SEQ_KEY) || '0', 10);
            if (!isNaN(stored) && stored >= 0) cursor = stored & 3;
            localStorage.setItem(SEQ_KEY, String((cursor + 1) & 3));
        } catch (_) {
            cursor = Object.keys(assignedVariants).length & 3;
        }
        assignedVariants[key] = cursor;
        return cursor;
    }

    function dots(x0, y0, cols, rows, gap, color, op, r) {
        const rad = r || 2.5;
        let s = `<g fill="${color}" fill-opacity="${op}">`;
        for (let i = 0; i < rows; i++) {
            for (let j = 0; j < cols; j++) {
                s += `<circle cx="${x0 + j * gap}" cy="${y0 + i * gap}" r="${rad}"/>`;
            }
        }
        return s + '</g>';
    }

    function diagDots(x0, y0, countX, countY, gap, color, op, r) {
        const rad = r || 2.5;
        let s = `<g fill="${color}" fill-opacity="${op}">`;
        for (let row = 0; row < countY; row++) {
            for (let col = 0; col < countX - row; col++) {
                s += `<circle cx="${x0 + col * gap + row * (gap * 0.5)}" cy="${y0 + row * gap * 0.86}" r="${rad}"/>`;
            }
        }
        return s + '</g>';
    }

    function rings(cx, cy, radii, color, sw, op, dash) {
        let s = `<g fill="none" stroke="${color}" stroke-width="${sw || 2}" stroke-opacity="${op == null ? 1 : op}"${dash ? ` stroke-dasharray="${dash}"` : ''}>`;
        radii.forEach((r) => { s += `<circle cx="${cx}" cy="${cy}" r="${r}"/>`; });
        return s + '</g>';
    }

    function star4(cx, cy, r, color, op) {
        const ir = r * 0.28;
        return `<path d="M${cx} ${cy - r} Q${cx + ir} ${cy - ir} ${cx + r} ${cy} Q${cx + ir} ${cy + ir} ${cx} ${cy + r} Q${cx - ir} ${cy + ir} ${cx - r} ${cy} Q${cx - ir} ${cy - ir} ${cx} ${cy - r} Z" fill="${color}" fill-opacity="${op == null ? 1 : op}"/>`;
    }

    function buildQrArtSvg(packName, variant) {
        const pack = normalizePack(packName);
        const v = ((variant % 4) + 4) % 4;
        let body = '';

        if (pack === 'studio') {
            // Option 1B: Petrol-Teal + Bright Cyan + Refined Warm Amber-Gold
            if (v === 0) {
                body += '<rect width="400" height="400" fill="#F9FCFB"/>';
                body += '<path d="M0 0 L310 0 C225 96, 138 118, 0 156 Z" fill="#084247"/>';
                body += '<path d="M0 0 L210 0 C152 64, 92 84, 0 106 Z" fill="#19A7A8"/>';
                body += '<path d="M0 400 L0 306 C135 256, 265 344, 400 282 L400 400 Z" fill="#0B666B"/>';
                body += '<path d="M18 124 C128 84, 218 68, 286 12" fill="none" stroke="#F0B94E" stroke-width="3.2" stroke-dasharray="9 7" stroke-linecap="round"/>';
                body += '<path d="M16 334 C146 286, 266 364, 388 312" fill="none" stroke="#F0B94E" stroke-width="3.2" stroke-dasharray="9 7" stroke-linecap="round"/>';
                body += '<circle cx="344" cy="56" r="28" fill="#F0B94E"/>';
                body += '<circle cx="344" cy="56" r="40" fill="none" stroke="#E8A438" stroke-width="2" stroke-opacity="0.55"/>';
                body += '<circle cx="48" cy="226" r="14" fill="#2EDBD0"/>';
                body += star4(356, 224, 11, '#0B666B', 0.7);
            } else if (v === 1) {
                body += '<rect width="400" height="400" fill="#FFFFFF"/>';
                body += '<rect x="0" y="0" width="248" height="236" fill="#0B666B"/>';
                body += '<rect x="16" y="16" width="216" height="204" fill="none" stroke="#F0B94E" stroke-width="2.6"/>';
                body += '<rect x="214" y="214" width="186" height="186" fill="#32DDD2" fill-opacity="0.34"/>';
                body += '<polygon points="0,285 115,400 0,400" fill="#F0B94E"/>';
                body += '<polygon points="285,0 400,0 400,115" fill="#083C41"/>';
                body += dots(28, 30, 4, 3, 13, '#F0B94E', 0.9, 2.5);
                body += dots(344, 240, 2, 6, 15, '#0B666B', 0.85, 3);
                body += '<line x1="256" y1="362" x2="366" y2="362" stroke="#E8A438" stroke-width="5"/>';
            } else if (v === 2) {
                body += '<rect width="400" height="400" fill="#FFFFFF"/>';
                body += '<path d="M0 0 L180 0 C110 72, 64 114, 0 176 Z" fill="#2EDBD0" fill-opacity="0.55"/>';
                body += '<path d="M400 400 L220 400 C290 328, 336 286, 400 224 Z" fill="#2EDBD0" fill-opacity="0.55"/>';
                body += '<circle cx="200" cy="200" r="168" fill="#084247"/>';
                body += '<circle cx="200" cy="200" r="176" fill="none" stroke="#E8A438" stroke-width="2.4" stroke-dasharray="10 7"/>';
                body += rings(344, 58, [12, 24, 36], '#E8A438', 2.4, 0.9);
                body += rings(56, 342, [12, 24, 36], '#0B6B70', 2.4, 0.75);
                body += star4(340, 340, 12, '#084247', 0.85);
                body += star4(58, 58, 10, '#FFFFFF', 0.9);
            } else {
                body += '<defs><linearGradient id="c1b3" x1="0" y1="1" x2="1" y2="0"><stop offset="0%" stop-color="#084247"/><stop offset="55%" stop-color="#11868A"/><stop offset="100%" stop-color="#3AE2D6"/></linearGradient></defs>';
                body += '<rect width="400" height="400" fill="#F5FBF9"/>';
                body += '<path d="M-20 345 C90 215, 225 255, 420 55 L420 148 C255 315, 115 275, -20 415 Z" fill="url(#c1b3)"/>';
                body += '<path d="M-15 292 C95 168, 225 208, 415 12 L415 40 C235 224, 105 186, -15 320 Z" fill="#F0B94E"/>';
                body += '<path d="M-10 112 C95 44, 165 124, 248 20" fill="none" stroke="#0B6B70" stroke-opacity="0.45" stroke-width="2.2"/>';
                body += '<path d="M168 386 C252 292, 315 362, 405 284" fill="none" stroke="#0B6B70" stroke-opacity="0.45" stroke-width="2.2"/>';
                body += dots(30, 32, 4, 3, 13, '#0B6B70', 0.45, 2.5);
                body += dots(312, 336, 4, 3, 13, '#E8A438', 0.75, 2.5);
            }
        } else if (pack === 'coastal') {
            // Option 2A: Neutral 60-30-10 Midnight Navy + Warm Alabaster + Gold & Blush
            if (v === 0) {
                body += '<rect width="400" height="400" fill="#FBF0F1"/>';
                body += '<path d="M0 0 L318 0 C235 88, 145 104, 0 156 Z" fill="#0E3847"/>';
                body += '<path d="M0 400 L0 322 C136 276, 266 348, 400 296 L400 400 Z" fill="#0E3847"/>';
                body += '<path d="M12 122 C122 86, 212 66, 290 10" fill="none" stroke="#F5C84B" stroke-width="3" stroke-dasharray="9 7" stroke-linecap="round"/>';
                body += '<path d="M14 348 C142 304, 268 370, 386 322" fill="none" stroke="#F5C84B" stroke-width="3" stroke-dasharray="9 7" stroke-linecap="round"/>';
                body += '<circle cx="388" cy="182" r="62" fill="#0E3847"/>';
                body += '<circle cx="388" cy="182" r="28" fill="#F5C84B"/>';
                body += '<circle cx="46" cy="212" r="18" fill="#0E3847"/>';
                body += '<circle cx="96" cy="392" r="28" fill="#F5C84B"/>';
                body += '<circle cx="308" cy="392" r="28" fill="#F5C84B"/>';
                body += '<circle cx="332" cy="58" r="7" fill="#0E3847"/>';
                body += '<circle cx="362" cy="88" r="5" fill="#F5C84B"/>';
                body += '<circle cx="52" cy="264" r="6" fill="#F5C84B"/>';
            } else if (v === 1) {
                body += '<rect width="400" height="400" fill="#F8F6F1"/>';
                body += '<path d="M0 0 L192 0 C118 74, 78 122, 0 184 Z" fill="#1C5366" fill-opacity="0.22"/>';
                body += '<path d="M0 0 L132 0 C82 52, 46 84, 0 128 Z" fill="#F7CAD3" fill-opacity="0.72"/>';
                body += '<path d="M0 308 C108 326, 178 360, 232 400 L0 400 Z" fill="#1C5366" fill-opacity="0.22"/>';
                body += '<circle cx="200" cy="200" r="166" fill="#0E3847"/>';
                body += '<g fill="none" stroke="#D9A526" stroke-width="2.4" stroke-linecap="round">';
                body += '<path d="M270 395 C295 342, 342 320, 395 270"/>';
                body += '<path d="M288 400 C312 354, 354 334, 400 288"/>';
                body += '<path d="M306 405 C328 368, 366 350, 405 306"/>';
                body += '<path d="M324 410 C346 382, 378 366, 410 324"/>';
                body += '</g>';
                body += star4(348, 52, 13, '#0E3847', 0.85);
                body += star4(318, 86, 8, '#D9A526', 0.9);
                body += star4(52, 336, 11, '#0E3847', 0.8);
            } else if (v === 2) {
                body += '<defs><linearGradient id="c2a2" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#174E61"/><stop offset="100%" stop-color="#0C2F3C"/></linearGradient></defs>';
                body += '<rect width="400" height="400" fill="#F9E5E8"/>';
                body += '<path d="M0 46 C125 -8, 255 128, 400 58 L400 342 C268 398, 132 272, 0 348 Z" fill="url(#c2a2)"/>';
                body += '<path d="M0 78 C122 24, 252 154, 400 88" fill="none" stroke="#F5C84B" stroke-width="2.6"/>';
                body += '<path d="M0 318 C132 246, 266 368, 400 312" fill="none" stroke="#FFFFFF" stroke-opacity="0.72" stroke-width="2.2"/>';
                body += '<circle cx="48" cy="44" r="38" fill="#F5C84B"/>';
                body += '<circle cx="354" cy="356" r="40" fill="#F5C84B"/>';
                body += star4(344, 42, 11, '#0E3847', 0.75);
                body += star4(44, 344, 11, '#0E3847', 0.75);
                body += star4(52, 232, 9, '#F7CAD3', 0.9);
            } else {
                body += '<rect width="400" height="400" fill="#FAF8F3"/>';
                body += '<path d="M0 0 L248 0 C295 82, 342 114, 400 132 L400 326 C220 318, 92 246, 0 182 Z" fill="#F6CE58" fill-opacity="0.88"/>';
                body += '<path d="M0 328 C128 348, 224 282, 400 318 L400 400 L0 400 Z" fill="#0E3847"/>';
                body += '<path d="M0 304 C128 326, 232 262, 400 296" fill="none" stroke="#0E3847" stroke-width="2.5"/>';
                body += '<g stroke="#0E3847" stroke-width="3" stroke-opacity="0.7"><line x1="20" y1="22" x2="108" y2="22"/><line x1="20" y1="32" x2="92" y2="32"/><line x1="20" y1="42" x2="76" y2="42"/></g>';
                body += `<g transform="translate(202,42) rotate(45)">${dots(0, 0, 4, 4, 10, '#0E3847', 0.85, 2.3)}</g>`;
                body += '<circle cx="44" cy="112" r="24" fill="#F7CAD3"/>';
                body += '<circle cx="356" cy="48" r="26" fill="#0E3847"/>';
            }
        } else if (pack === 'coral') {
            // Option 4B: Feminine Coral-Rose + Sunny Warm Yellow + Subtle Espresso
            if (v === 0) {
                body += '<rect width="400" height="400" fill="#FDF5F2"/>';
                body += '<path d="M56 364 L56 172 A144 144 0 0 1 200 28 L200 364 Z" fill="#E6737C"/>';
                body += '<path d="M200 28 A144 144 0 0 1 344 172 L344 364 L200 364 Z" fill="#F8CA52"/>';
                body += '<rect x="0" y="0" width="200" height="400" fill="#FBD8DA" fill-opacity="0.28"/>';
                body += '<path d="M0 246 A102 102 0 0 1 102 348 L102 400 L0 400 Z" fill="#F8CA52"/>';
                body += '<path d="M400 0 L400 132 A132 132 0 0 1 268 0 Z" fill="#E6737C" fill-opacity="0.72"/>';
                body += '<path d="M42 374 L42 172 A158 158 0 0 1 358 172 L358 374 Z" fill="none" stroke="#4A2B18" stroke-width="2.4"/>';
            } else if (v === 1) {
                body += '<rect width="400" height="400" fill="#FDF5F2"/>';
                body += '<path d="M0 0 L248 0 C186 78, 108 62, 0 136 Z" fill="#E2626D"/>';
                body += '<path d="M0 0 L196 0 C142 54, 82 44, 0 96 Z" fill="#F29EA5" fill-opacity="0.65"/>';
                body += '<path d="M400 400 L152 400 C216 324, 294 338, 400 264 Z" fill="#E2626D"/>';
                body += '<path d="M400 400 L214 400 C266 346, 326 356, 400 302 Z" fill="#F4A7AE" fill-opacity="0.65"/>';
                body += '<circle cx="312" cy="78" r="34" fill="#F7C94D"/>';
                body += '<circle cx="312" cy="78" r="46" fill="none" stroke="#F7C94D" stroke-width="2.4"/>';
                body += rings(0, 148, [26, 40, 54, 68], '#4A2B18', 1.8, 0.55);
                body += rings(400, 252, [26, 40, 54, 68], '#4A2B18', 1.8, 0.55);
                body += '<circle cx="48" cy="332" r="24" fill="#F7C94D" fill-opacity="0.82"/>';
                body += '<circle cx="88" cy="364" r="8" fill="#E2626D"/>';
                body += '<circle cx="236" cy="46" r="6" fill="#4A2B18" fill-opacity="0.65"/>';
            } else if (v === 2) {
                body += '<defs><linearGradient id="c4b2r" x1="0" y1="1" x2="1" y2="0"><stop offset="0%" stop-color="#D95360"/><stop offset="100%" stop-color="#EF848C"/></linearGradient><linearGradient id="c4b2g" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#FAD360"/><stop offset="100%" stop-color="#E5AE2A"/></linearGradient></defs>';
                body += '<rect width="400" height="400" fill="#FCF4F0"/>';
                body += '<path d="M-20 356 C86 244, 212 290, 420 76 L420 156 C228 352, 98 308, -20 426 Z" fill="url(#c4b2r)"/>';
                body += '<path d="M188 0 L288 0 C252 68, 304 114, 412 102 L412 166 C268 182, 206 106, 224 0 Z" fill="url(#c4b2g)"/>';
                body += '<path d="M-12 248 C92 162, 162 212, 274 78" fill="none" stroke="#4A2B18" stroke-opacity="0.72" stroke-width="2.2"/>';
                body += '<path d="M98 392 C192 294, 286 356, 408 242" fill="none" stroke="#4A2B18" stroke-opacity="0.68" stroke-width="2.2"/>';
                body += '<path d="M-10 124 C74 42, 138 112, 198 18" fill="none" stroke="#E5AE2A" stroke-width="2.6"/>';
                body += '<circle cx="62" cy="72" r="14" fill="#F7C94D" fill-opacity="0.7"/>';
                body += '<circle cx="348" cy="342" r="16" fill="#E6737C" fill-opacity="0.65"/>';
            } else {
                body += '<rect width="400" height="400" fill="#FDF6F3"/>';
                body += '<path d="M0 0 L190 0 C156 82, 84 128, 0 154 Z" fill="#E46B75"/>';
                body += '<path d="M400 400 L210 400 C244 318, 316 272, 400 246 Z" fill="#E46B75"/>';
                body += '<circle cx="348" cy="64" r="56" fill="#F8CA52"/>';
                body += '<circle cx="52" cy="336" r="54" fill="#F8CA52"/>';
                body += '<path d="M236 0 C256 96, 312 146, 400 162" fill="none" stroke="#4A2B18" stroke-width="2.2"/>';
                body += '<path d="M0 238 C88 254, 144 304, 164 400" fill="none" stroke="#4A2B18" stroke-width="2.2"/>';
                body += dots(26, 178, 3, 4, 11, '#E46B75', 0.65, 2.2);
                body += dots(344, 186, 3, 4, 11, '#E46B75', 0.65, 2.2);
                body += '<circle cx="152" cy="36" r="18" fill="#F8CA52" fill-opacity="0.8"/>';
                body += '<circle cx="248" cy="364" r="18" fill="#F8CA52" fill-opacity="0.8"/>';
            }
        } else {
            // Option 3A: Terracotta Architectural Symmetry Quartet
            if (v === 0) {
                body += '<rect width="400" height="400" fill="#CC7342"/>';
                body += '<polygon points="140,0 400,0 400,260" fill="#4E3222"/>';
                body += '<polygon points="0,168 232,400 0,400" fill="#F4CEB0"/>';
                body += diagDots(282, 22, 5, 5, 14, '#F8E3D0', 0.72, 2.6);
                body += diagDots(22, 294, 5, 4, 14, '#FFFFFF', 0.85, 2.5);
            } else if (v === 1) {
                body += '<rect width="400" height="400" fill="#F4CEB0"/>';
                body += '<polygon points="0,78 78,0 400,322 322,400" fill="#CC7342"/>';
                body += '<polygon points="274,0 342,0 0,342 0,274" fill="#4E3222"/>';
                body += '<polygon points="400,118 400,186 186,400 118,400" fill="#4E3222"/>';
                body += '<line x1="0" y1="98" x2="98" y2="0" stroke="#FAF5EE" stroke-width="5"/>';
                body += '<line x1="302" y1="400" x2="400" y2="302" stroke="#FAF5EE" stroke-width="5"/>';
                body += '<line x1="256" y1="0" x2="0" y2="256" stroke="#CC7342" stroke-width="3.5"/>';
                body += '<line x1="400" y1="100" x2="100" y2="400" stroke="#CC7342" stroke-width="3.5"/>';
            } else if (v === 2) {
                body += '<rect width="400" height="400" fill="#FAF5EE"/>';
                body += '<rect x="200" y="0" width="200" height="200" fill="#CC7342"/>';
                body += '<polygon points="200,0 400,0 300,100" fill="#4E3222"/>';
                body += '<polygon points="200,100 300,200 200,200" fill="#4E3222"/>';
                body += '<polygon points="300,100 400,200 300,200 250,150" fill="#E39A6C"/>';
                body += '<rect x="0" y="200" width="200" height="200" fill="#CC7342"/>';
                body += '<polygon points="0,200 100,300 0,400" fill="#4E3222"/>';
                body += '<polygon points="100,200 200,200 200,300" fill="#4E3222"/>';
                body += '<polygon points="100,300 200,300 150,350" fill="#9E5630"/>';
                body += '<path d="M36 200 A164 164 0 0 1 200 36" fill="none" stroke="#CC7342" stroke-width="3" stroke-dasharray="9 7"/>';
                body += '<path d="M364 200 A164 164 0 0 1 200 364" fill="none" stroke="#CC7342" stroke-width="3" stroke-dasharray="9 7"/>';
                body += '<polyline points="20,126 20,20 126,20" fill="none" stroke="#CC7342" stroke-width="2.6"/>';
                body += '<polyline points="274,380 380,380 380,274" fill="none" stroke="#CC7342" stroke-width="2.6"/>';
            } else {
                body += '<rect width="400" height="400" fill="#FAF5EE"/>';
                body += '<polygon points="0,336 336,0 400,0 400,64 64,400 0,400" fill="#4E3222"/>';
                body += '<polygon points="0,276 276,0 336,0 0,336" fill="#CC7342"/>';
                body += '<polygon points="64,400 400,64 400,128 128,400" fill="#F2C9A8"/>';
                body += '<rect x="26" y="26" width="348" height="348" fill="none" stroke="#4E3222" stroke-width="2.6"/>';
                body += '<line x1="0" y1="242" x2="242" y2="0" stroke="#CC7342" stroke-width="2.5"/>';
                body += '<line x1="158" y1="400" x2="400" y2="158" stroke="#4E3222" stroke-width="2.5"/>';
            }
        }

        return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 400" preserveAspectRatio="xMidYMid slice" aria-hidden="true">${body}</svg>`;
    }

    function buildHeroArtSvg(packName) {
        const pack = normalizePack(packName);
        let body = '';

        if (pack === 'studio') {
            // 1B Symmetrical Petrol-Teal & Aqua geometric chevron + Warm-Amber vertex
            body += '<defs><linearGradient id="hs1b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#0D666B"/><stop offset="100%" stop-color="#08393E"/></linearGradient></defs>';
            body += '<rect width="800" height="360" fill="url(#hs1b)"/>';
            body += '<polygon points="0,0 220,0 100,180 220,360 0,360" fill="#0F767C" fill-opacity="0.62"/>';
            body += '<polygon points="0,0 136,0 40,180 136,360 0,360" fill="#19A5A7" fill-opacity="0.55"/>';
            body += '<polygon points="172,0 198,0 78,180 198,360 172,360 52,180" fill="#2EDBD0" fill-opacity="0.78"/>';
            body += '<polyline points="234,0 114,180 234,360" fill="none" stroke="#F0B94E" stroke-width="3" stroke-dasharray="10 7" stroke-linecap="round"/>';
            body += '<circle cx="114" cy="180" r="16" fill="#F0B94E"/>';
            body += '<circle cx="114" cy="180" r="28" fill="none" stroke="#F0B94E" stroke-opacity="0.45" stroke-width="2"/>';
            body += dots(244, 148, 4, 4, 14, '#8BF2EA', 0.45, 2.2);
        } else if (pack === 'coastal') {
            // 2A Symmetrical Midnight Navy concentric arches + dashed Sunny Gold orbit + Blush arc
            body += '<defs><linearGradient id="hc2a" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#134457"/><stop offset="100%" stop-color="#0B2A36"/></linearGradient></defs>';
            body += '<rect width="800" height="360" fill="url(#hc2a)"/>';
            body += '<circle cx="0" cy="180" r="252" fill="#185066" fill-opacity="0.62"/>';
            body += '<circle cx="0" cy="180" r="188" fill="#1F6078" fill-opacity="0.48"/>';
            body += '<circle cx="0" cy="180" r="118" fill="#0E3847"/>';
            body += '<circle cx="0" cy="180" r="214" fill="none" stroke="#F5C84B" stroke-width="3" stroke-dasharray="10 7" stroke-linecap="round"/>';
            body += '<circle cx="0" cy="180" r="152" fill="none" stroke="#F7CAD3" stroke-opacity="0.65" stroke-width="2.2"/>';
            body += '<circle cx="58" cy="180" r="18" fill="#F5C84B"/>';
            body += star4(152, 74, 9, '#F7CAD3', 0.9);
            body += star4(152, 286, 9, '#F7CAD3', 0.9);
            body += dots(256, 152, 4, 3, 14, '#F5C84B', 0.42, 2.1);
        } else if (pack === 'coral') {
            // 4B Symmetrical feminine sunrise arches + Espresso concentric hairlines
            body += '<defs><linearGradient id="hcr4b" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#DF606B"/><stop offset="100%" stop-color="#B13847"/></linearGradient></defs>';
            body += '<rect width="800" height="360" fill="url(#hcr4b)"/>';
            body += '<circle cx="0" cy="180" r="244" fill="#E97982" fill-opacity="0.52"/>';
            body += '<circle cx="0" cy="180" r="174" fill="#F7C84E"/>';
            body += '<circle cx="0" cy="180" r="114" fill="#D6505D"/>';
            body += rings(0, 180, [194, 214, 234], '#4A2B18', 2, 0.65);
            body += '<circle cx="0" cy="180" r="144" fill="none" stroke="#FFF5E0" stroke-opacity="0.78" stroke-width="2"/>';
            body += '<circle cx="56" cy="180" r="16" fill="#F7C84E"/>';
            body += dots(254, 150, 3, 4, 14, '#FFEAB0', 0.65, 2.2);
        } else {
            // 3A Symmetrical Swiss mitered Terracotta & Peach chevron bands on Deep Espresso
            body += '<defs><linearGradient id="ht3a" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#5C3C28"/><stop offset="100%" stop-color="#422A1B"/></linearGradient></defs>';
            body += '<rect width="800" height="360" fill="url(#ht3a)"/>';
            body += '<polygon points="0,0 92,0 272,180 92,360 0,360 180,180" fill="#CC7342"/>';
            body += '<polygon points="118,0 156,0 336,180 156,360 118,360 298,180" fill="#F4CEB0" fill-opacity="0.88"/>';
            body += '<polygon points="0,26 154,180 0,334" fill="#3A2416"/>';
            body += '<polyline points="104,0 284,180 104,360" fill="none" stroke="#FAF5EE" stroke-opacity="0.55" stroke-width="2.2"/>';
            let dotTri = '<g fill="#F4CEB0" fill-opacity="0.85">';
            for (let row = 0; row < 5; row++) {
                const count = 5 - row;
                const startY = 180 - (count - 1) * 14;
                for (let i = 0; i < count; i++) {
                    dotTri += `<circle cx="${26 + row * 18}" cy="${startY + i * 28}" r="2.5"/>`;
                }
            }
            body += dotTri + '</g>';
        }

        return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 360" preserveAspectRatio="xMinYMid slice" aria-hidden="true">${body}</svg>`;
    }

    function renderHeroPatterns(packName) {
        const pack = normalizePack(packName || document.documentElement.getAttribute('data-theme-pack') || 'studio');
        const svg = buildHeroArtSvg(pack);
        document.querySelectorAll('.hero-petrol').forEach((hero) => {
            let layer = hero.querySelector('.hero-petrol__art');
            if (!layer) {
                layer = document.createElement('div');
                layer.className = 'hero-petrol__art';
                layer.setAttribute('aria-hidden', 'true');
                hero.insertBefore(layer, hero.firstChild);
            }
            layer.innerHTML = svg;
        });
    }

    function renderQrArtCard(container, payloadText, sessionId, token, qrSize) {
        if (!container) return;
        const pack = normalizePack(document.documentElement.getAttribute('data-theme-pack') || 'studio');
        const spec = PACKS[pack];
        const variant = pickVariant(sessionId, token);
        const px = qrSize || 204;

        container.dataset.qrPayload = payloadText;
        container.dataset.qrSessionId = String(sessionId);
        container.dataset.qrToken = String(token);
        container.dataset.qrSize = String(px);

        container.classList.add('qr-art-card');
        container.innerHTML =
            `<div class="qr-art-card__bg" aria-hidden="true">${buildQrArtSvg(pack, variant)}</div>` +
            `<div class="qr-art-card__quiet"></div>`;

        const quietEl = container.querySelector('.qr-art-card__quiet');
        if (global.BarcodeQR && quietEl) {
            global.BarcodeQR.render(quietEl, payloadText, px, {
                eyeColor: spec.qrEye,
                dataColor: spec.qrData
            });
        }
    }

    function refreshMountedQrCards() {
        document.querySelectorAll('.qr-art-card[data-qr-payload]').forEach((el) => {
            renderQrArtCard(
                el,
                el.dataset.qrPayload,
                Number(el.dataset.qrSessionId || 0),
                el.dataset.qrToken || '',
                Number(el.dataset.qrSize || 204)
            );
        });
    }

    function renderPreviewThumbs() {
        document.querySelectorAll('[data-pack-thumb]').forEach((el) => {
            const pack = normalizePack(el.getAttribute('data-pack-thumb'));
            el.innerHTML = buildQrArtSvg(pack, 0);
        });
    }

    global.BarcodeThemeArt = {
        PACKS: PACKS,
        normalizePack: normalizePack,
        pickVariant: pickVariant,
        buildQrArtSvg: buildQrArtSvg,
        buildHeroArtSvg: buildHeroArtSvg,
        renderHeroPatterns: renderHeroPatterns,
        renderQrArtCard: renderQrArtCard,
        refreshMountedQrCards: refreshMountedQrCards,
        renderPreviewThumbs: renderPreviewThumbs
    };
})(window);

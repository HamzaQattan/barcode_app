/* Minimal zero-dependency QR Code (Byte mode, ECC Level M, Versions 1..6)
   Renders crisp local SVG QR codes without sending lecture tokens to any external service. */
(function (global) {
    'use strict';

    // GF(256) with primitive polynomial 0x11D
    const EXP = new Uint8Array(512);
    const LOG = new Uint8Array(256);
    {
        let x = 1;
        for (let i = 0; i < 255; i++) {
            EXP[i] = x;
            LOG[x] = i;
            x <<= 1;
            if (x & 0x100) x ^= 0x11D;
        }
        for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
    }

    function gfMul(a, b) {
        return (a === 0 || b === 0) ? 0 : EXP[LOG[a] + LOG[b]];
    }

    function rsGenerator(degree) {
        let poly = [1];
        for (let i = 0; i < degree; i++) {
            const next = new Array(poly.length + 1).fill(0);
            const factor = EXP[i];
            for (let j = 0; j < poly.length; j++) {
                next[j] ^= poly[j];
                next[j + 1] ^= gfMul(poly[j], factor);
            }
            poly = next;
        }
        return poly;
    }

    function rsRemainder(data, ecCount) {
        const gen = rsGenerator(ecCount);
        const res = new Uint8Array(ecCount);
        for (let i = 0; i < data.length; i++) {
            const factor = data[i] ^ res[0];
            res.copyWithin(0, 1);
            res[ecCount - 1] = 0;
            if (factor !== 0) {
                for (let j = 0; j < ecCount; j++) {
                    res[j] ^= gfMul(gen[j + 1], factor);
                }
            }
        }
        return res;
    }

    // Version table for ECC Level M: [totalDataBytes, ecBytesPerBlock, numBlocks, alignmentCoords]
    const VERSIONS_M = {
        1: { data: 16, ec: 10, blocks: 1, align: [] },
        2: { data: 28, ec: 16, blocks: 1, align: [6, 18] },
        3: { data: 44, ec: 26, blocks: 1, align: [6, 22] },
        4: { data: 64, ec: 18, blocks: 2, align: [6, 26] },
        5: { data: 86, ec: 24, blocks: 2, align: [6, 30] },
        6: { data: 108, ec: 16, blocks: 4, align: [6, 34] }
    };

    function encodeQr(text) {
        const bytes = new TextEncoder().encode(text);
        let version = 0;
        for (let v = 1; v <= 6; v++) {
            if (bytes.length + 2 <= VERSIONS_M[v].data) {
                version = v;
                break;
            }
        }
        if (!version) throw new Error('Payload too long for QR v1..v6');

        const spec = VERSIONS_M[version];
        const size = version * 4 + 17;

        // Build bit buffer: Mode=0100 (4 bits), Length (8 bits), Byte data, Terminator + Padding
        const bits = [];
        const pushBits = (val, len) => {
            for (let i = len - 1; i >= 0; i--) bits.push((val >>> i) & 1);
        };
        pushBits(0b0100, 4);
        pushBits(bytes.length, 8);
        for (const b of bytes) pushBits(b, 8);
        const capBits = spec.data * 8;
        pushBits(0, Math.min(4, capBits - bits.length));
        while (bits.length % 8 !== 0) bits.push(0);
        let padToggle = 0;
        while (bits.length < capBits) {
            pushBits(padToggle ? 0x11 : 0xEC, 8);
            padToggle ^= 1;
        }

        const dataBytes = new Uint8Array(spec.data);
        for (let i = 0; i < spec.data; i++) {
            let v = 0;
            for (let b = 0; b < 8; b++) v = (v << 1) | bits[i * 8 + b];
            dataBytes[i] = v;
        }

        // Split into equal blocks (all v1..v6 Level M have equal block sizes)
        const blockLen = spec.data / spec.blocks;
        const dataBlocks = [];
        const ecBlocks = [];
        for (let i = 0; i < spec.blocks; i++) {
            const slice = dataBytes.subarray(i * blockLen, (i + 1) * blockLen);
            dataBlocks.push(slice);
            ecBlocks.push(rsRemainder(slice, spec.ec));
        }

        const codewords = [];
        for (let i = 0; i < blockLen; i++) {
            for (let b = 0; b < spec.blocks; b++) codewords.push(dataBlocks[b][i]);
        }
        for (let i = 0; i < spec.ec; i++) {
            for (let b = 0; b < spec.blocks; b++) codewords.push(ecBlocks[b][i]);
        }

        // Initialize matrix (-1 = empty, 0 = light, 1 = dark) & function-module mask
        const grid = Array.from({ length: size }, () => new Int8Array(size).fill(-1));
        const isFn = Array.from({ length: size }, () => new Uint8Array(size));

        const setFn = (r, c, dark) => {
            if (r >= 0 && r < size && c >= 0 && c < size) {
                grid[r][c] = dark ? 1 : 0;
                isFn[r][c] = 1;
            }
        };

        // Finder patterns + separators
        const drawFinder = (tr, tc) => {
            for (let r = -1; r <= 7; r++) {
                for (let c = -1; c <= 7; c++) {
                    const rr = tr + r, cc = tc + c;
                    if (rr < 0 || rr >= size || cc < 0 || cc >= size) continue;
                    const inOuter = r >= 0 && r <= 6 && c >= 0 && c <= 6;
                    const dark = inOuter && (
                        r === 0 || r === 6 || c === 0 || c === 6 ||
                        (r >= 2 && r <= 4 && c >= 2 && c <= 4)
                    );
                    setFn(rr, cc, dark);
                }
            }
        };
        drawFinder(0, 0);
        drawFinder(0, size - 7);
        drawFinder(size - 7, 0);

        // Timing patterns
        for (let i = 8; i < size - 8; i++) {
            setFn(6, i, i % 2 === 0);
            setFn(i, 6, i % 2 === 0);
        }

        // Alignment patterns
        for (const r of spec.align) {
            for (const c of spec.align) {
                if (isFn[r][c]) continue;
                for (let dr = -2; dr <= 2; dr++) {
                    for (let dc = -2; dc <= 2; dc++) {
                        const dark = Math.max(Math.abs(dr), Math.abs(dc)) !== 1;
                        setFn(r + dr, c + dc, dark);
                    }
                }
            }
        }

        // Reserve format info & dark module
        for (let i = 0; i <= 8; i++) {
            if (!isFn[8][i]) setFn(8, i, false);
            if (!isFn[i][8]) setFn(i, 8, false);
        }
        for (let i = size - 8; i < size; i++) {
            setFn(8, i, false);
            setFn(i, 8, false);
        }
        setFn(4 * version + 9, 8, true);

        // Place data bits (zigzag right-to-left, skipping column 6)
        let bitIdx = 0;
        const totalBits = codewords.length * 8;
        let upward = true;
        for (let col = size - 1; col >= 1; col -= 2) {
            if (col === 6) col = 5;
            for (let step = 0; step < size; step++) {
                const row = upward ? size - 1 - step : step;
                for (let dx = 0; dx < 2; dx++) {
                    const c = col - dx;
                    if (!isFn[row][c]) {
                        let dark = 0;
                        if (bitIdx < totalBits) {
                            dark = (codewords[bitIdx >>> 3] >>> (7 - (bitIdx & 7))) & 1;
                            bitIdx++;
                        }
                        grid[row][c] = dark;
                    }
                }
            }
            upward = !upward;
        }

        // Apply Mask 0: (r + c) % 2 === 0 (clean & deterministic)
        const maskId = 0;
        for (let r = 0; r < size; r++) {
            for (let c = 0; c < size; c++) {
                if (!isFn[r][c] && ((r + c) % 2 === 0)) {
                    grid[r][c] ^= 1;
                }
            }
        }

        // Format info for ECC M (00) + mask 0 (000) -> data=00000 -> BCH+XOR(0x5412) = 0x5412
        let fmt = (0b00 << 3) | maskId;
        let rem = fmt;
        for (let i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
        const formatBits = ((fmt << 10) | rem) ^ 0x5412;

        const setFmtBit = (r, c, idx) => {
            grid[r][c] = (formatBits >>> idx) & 1;
        };
        for (let i = 0; i <= 5; i++) setFmtBit(8, i, 14 - i);
        setFmtBit(8, 7, 8);
        setFmtBit(8, 8, 7);
        setFmtBit(7, 8, 6);
        for (let i = 0; i <= 5; i++) setFmtBit(5 - i, 8, 5 - i);
        for (let i = 0; i <= 6; i++) setFmtBit(size - 1 - i, 8, 14 - i);
        for (let i = 0; i <= 7; i++) setFmtBit(8, size - 8 + i, 7 - i);

        return { size, grid };
    }

    function renderQrSvg(container, text, pixelSize, options) {
        if (!container) return;
        const { size, grid } = encodeQr(text);
        const quiet = 2;
        const total = size + quiet * 2;
        const px = pixelSize || 236;
        const eyeColor = (options && options.eyeColor) || '#0E4E54';
        const dataColor = (options && options.dataColor) || '#0D1F23';

        let eyeRects = '';
        let dataRects = '';
        const isEye = (r, c) =>
            (r < 7 && c < 7) ||
            (r < 7 && c >= size - 7) ||
            (r >= size - 7 && c < 7);

        for (let r = 0; r < size; r++) {
            for (let c = 0; c < size; c++) {
                if (grid[r][c] === 1) {
                    const rect = `<rect x="${c + quiet}" y="${r + quiet}" width="1" height="1"/>`;
                    if (isEye(r, c)) eyeRects += rect;
                    else dataRects += rect;
                }
            }
        }

        container.innerHTML =
            `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="0 0 ${total} ${total}" role="img" aria-label="رمز حضور المحاضرة" shape-rendering="crispEdges">` +
            `<rect width="${total}" height="${total}" fill="#FFFFFF"/>` +
            `<g fill="${eyeColor}">${eyeRects}</g>` +
            `<g fill="${dataColor}">${dataRects}</g>` +
            `</svg>`;
    }

    global.BarcodeQR = { render: renderQrSvg };
})(window);

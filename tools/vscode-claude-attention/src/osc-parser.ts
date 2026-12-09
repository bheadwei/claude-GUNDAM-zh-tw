// -- Terminal data parsing --
// Detects:
//   1) OSC 9 ; <body> BEL|ST
//   2) OSC 777 ; notify ; <title> ; <body> BEL|ST
// Terminators: BEL (0x07) or ST (ESC \ -> \x1b\\)
// Additionally unwraps tmux passthrough: ESC P tmux; <payload> ESC \, restoring \x1b\x1b to \x1b inside <payload>
// Reference: tmux FAQ on passthrough / DCS tmux; prefix (see the description above)

export type ParsedNotification = { kind: 'osc9' | 'osc777'; title?: string; body: string };

export class OscParser {
    private buffer = '';

    constructor(
        private readonly onNotify: (n: ParsedNotification) => void,
        private readonly ignoreOsc9_4: boolean
    ) { }

    feed(chunk: string) {
        this.buffer += chunk;
        if (this.buffer.length > 256 * 1024) {
            this.buffer = this.buffer.slice(-128 * 1024);
        }
        // First unwrap tmux DCS passthrough (possibly nested) so the inner payload becomes a normal stream
        this.unwrapTmuxPassthrough();

        const ESC = '\x1b';
        const BEL = '\x07';
        const OSC_PREFIX = ESC + ']';
        const ST = ESC + '\\';

        while (true) {
            const start = this.buffer.indexOf(OSC_PREFIX);
            if (start === -1) {
                if (this.buffer.length > 4096) this.buffer = this.buffer.slice(-4096);
                return;
            }
            const afterStart = start + OSC_PREFIX.length;
            const endBel = this.buffer.indexOf(BEL, afterStart);
            const endSt = this.buffer.indexOf(ST, afterStart);

            let end = -1;
            let consume = 0;
            if (endBel !== -1 && (endSt === -1 || endBel < endSt)) {
                end = endBel; consume = 1;
            } else if (endSt !== -1) {
                end = endSt; consume = 2;
            } else {
                if (start > 0) this.buffer = this.buffer.slice(start);
                return;
            }

            const content = this.buffer.slice(afterStart, end);
            this.buffer = this.buffer.slice(end + consume);

            this.tryParseOsc(content);
        }
    }

    private tryParseOsc(content: string) {
        const s = content.trim();

        if (s.startsWith('9;')) {
            // Ghostty: 9;4 may indicate progress updates; optionally ignore
            if (this.ignoreOsc9_4 && s.startsWith('9;4;')) return;
            const body = s.slice(2).trim();
            if (body.length > 0) this.onNotify({ kind: 'osc9', body });
            return;
        }

        if (s.startsWith('777;')) {
            // 777;notify;title;body
            const parts = s.split(';');
            if (parts.length >= 2 && parts[1].toLowerCase() === 'notify') {
                const title = parts.length >= 3 ? parts[2] : 'Terminal';
                const body = parts.length >= 4 ? parts.slice(3).join(';') : '';
                if (body.length > 0 || title.length > 0) {
                    this.onNotify({ kind: 'osc777', title, body });
                }
            }
            return;
        }

        // Ignore other OSC types
    }

    // Unwrap ESC P tmux; ... ESC \ and turn inner \x1b\x1b sequences back into \x1b
    private unwrapTmuxPassthrough() {
        const ESC = '\x1b';
        const DCS_TMUX = ESC + 'Ptmux;';
        const ST = ESC + '\\';

        // Use a loop to handle multiple or nested frames
        // If the frame is incomplete (no ST), wait for the next chunk
        while (true) {
            const i = this.buffer.indexOf(DCS_TMUX);
            if (i === -1) return;

            const after = i + DCS_TMUX.length;
            const end = this.buffer.indexOf(ST, after);
            if (end === -1) {
                // Incomplete frame: keep data from i onward to control memory growth and wait for more
                if (i > 0) this.buffer = this.buffer.slice(i);
                return;
            }

            // Extract the inner payload and convert \x1b\x1b back to \x1b
            const inner = this.buffer.slice(after, end).replace(/\x1b\x1b/g, '\x1b');
            // Replace the entire DCS block with the inner payload, then continue to process the next block
            this.buffer = this.buffer.slice(0, i) + inner + this.buffer.slice(end + ST.length);
        }
    }
}

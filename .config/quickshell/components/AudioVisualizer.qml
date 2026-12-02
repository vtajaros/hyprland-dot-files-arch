import QtQuick
import "../theme"
import "../services"

// Reusable GPU-accelerated Canvas spectrum visualizer with independent per-instance
// style, vertical alignment, true stereo/L/R/mono channel mapping, frequency flip,
// arbitrary bar-count resampling, and peak-hold tracking.
Item {
    id: root

    property var leftValues: Cava.leftValues
    property var rightValues: Cava.rightValues
    property int frameTick: Cava.frameTick
    property string style: "wave"       // "wave" | "bars" | "mirror" | "peaks" | "led" | "line"
    property string align: "bottom"     // "bottom" | "top" | "center"
    property string channel: "stereo"   // "stereo" | "mono" | "left" | "right"
    property bool reverseFreq: false
    property bool invert: false
    property int barCount: 48
    property color accentColor: Colors.accent
    property color secondaryColor: Colors.secondary
    property real fillOpacity: 0.22
    property real sensitivity: Cava.sensitivity / 100.0
    property real maxHeightRatio: 0.85
    property bool active: true

    property var _peaks: []

    Behavior on opacity {
        NumberAnimation {
            duration: 240
            easing.type: Easing.OutCubic
        }
    }

    function _triggerPaint() {
        if (root.active && root.visible && root.opacity > 0.01 && canvas.width > 0 && canvas.height > 0) {
            canvas.requestPaint();
        }
    }

    onFrameTickChanged: _triggerPaint()
    onStyleChanged: _triggerPaint()
    onAlignChanged: _triggerPaint()
    onChannelChanged: _triggerPaint()
    onReverseFreqChanged: _triggerPaint()
    onInvertChanged: _triggerPaint()
    onBarCountChanged: {
        _peaks = [];
        _triggerPaint();
    }
    onAccentColorChanged: _triggerPaint()
    onSecondaryColorChanged: _triggerPaint()
    onFillOpacityChanged: _triggerPaint()
    onSensitivityChanged: _triggerPaint()
    onVisibleChanged: _triggerPaint()
    onOpacityChanged: _triggerPaint()
    onActiveChanged: _triggerPaint()
    onMaxHeightRatioChanged: _triggerPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderTarget: Canvas.FramebufferObject
        renderStrategy: Canvas.Cooperative

        onWidthChanged: root._triggerPaint()
        onHeightChanged: root._triggerPaint()

        function clamp01(v) {
            return Math.max(0.0, Math.min(1.0, (v || 0) * root.sensitivity));
        }

        function resample(src, targetCount) {
            var n = src ? src.length : 0;
            if (n === 0 || targetCount <= 0) return [];
            var out = new Array(targetCount);
            if (targetCount === 1) {
                out[0] = src[0];
                return out;
            }
            if (n === targetCount) {
                for (var i = 0; i < n; i++) out[i] = src[i];
                return out;
            }
            if (targetCount < n) {
                var ratio = n / targetCount;
                for (var j = 0; j < targetCount; j++) {
                    var start = Math.floor(j * ratio);
                    var end = Math.min(n, Math.max(start + 1, Math.floor((j + 1) * ratio)));
                    var sum = 0.0;
                    var pk = 0.0;
                    for (var k = start; k < end; k++) {
                        var v = src[k] || 0;
                        sum += v;
                        if (v > pk) pk = v;
                    }
                    out[j] = (sum / (end - start)) * 0.6 + pk * 0.4;
                }
                return out;
            }
            // Linear interpolation when upsampling above 80 bins
            for (var u = 0; u < targetCount; u++) {
                var pos = (u / (targetCount - 1)) * (n - 1);
                var lo = Math.floor(pos);
                var hi = Math.min(n - 1, lo + 1);
                var frac = pos - lo;
                out[u] = (src[lo] || 0) * (1.0 - frac) + (src[hi] || 0) * frac;
            }
            return out;
        }

        function reversed(arr) {
            var out = new Array(arr.length);
            for (var i = 0; i < arr.length; i++) out[i] = arr[arr.length - 1 - i];
            return out;
        }

        function buildSeries() {
            var L = root.leftValues || [];
            var R = root.rightValues || [];
            var bins = Math.max(L.length, R.length);
            if (bins === 0) return [];

            var count = Math.max(8, root.barCount);
            var ch = root.channel;
            var flip = root.reverseFreq;
            var st = root.style;

            if (ch === "stereo") {
                var half = Math.floor(count / 2);
                var rightCount = count - half;
                var resL = resample(L, half);
                var resR = resample(R, rightCount);
                // Default stereo layout: bass at center radiating outward (left high->low, right low->high)
                var leftPart = flip ? resL : reversed(resL);
                var rightPart = flip ? reversed(resR) : resR;
                return leftPart.concat(rightPart);
            }

            var base;
            if (ch === "left") {
                base = L;
            } else if (ch === "right") {
                base = R;
            } else {
                base = new Array(bins);
                for (var i = 0; i < bins; i++) {
                    base[i] = ((L[i] || 0) + (R[i] || 0)) * 0.5;
                }
            }

            if (st === "mirror") {
                var mHalf = Math.floor(count / 2);
                var mSide = resample(base, mHalf);
                var lMirror = flip ? mSide : reversed(mSide);
                var rMirror = flip ? reversed(mSide) : mSide;
                if (count % 2 === 1) rMirror.unshift(rMirror[0] || 0);
                return lMirror.concat(rMirror);
            }

            var res = resample(base, count);
            return flip ? reversed(res) : res;
        }

        function drawRoundRect(ctx, x, y, w, h, r) {
            if (h <= 0.4 || w <= 0.4) return;
            var radius = Math.max(0, Math.min(r, w * 0.5, h * 0.5));
            ctx.beginPath();
            ctx.moveTo(x + radius, y);
            ctx.lineTo(x + w - radius, y);
            ctx.quadraticCurveTo(x + w, y, x + w, y + radius);
            ctx.lineTo(x + w, y + h - radius);
            ctx.quadraticCurveTo(x + w, y + h, x + w - radius, y + h);
            ctx.lineTo(x + radius, y + h);
            ctx.quadraticCurveTo(x, y + h, x, y + h - radius);
            ctx.lineTo(x, y + radius);
            ctx.quadraticCurveTo(x, y, x + radius, y);
            ctx.closePath();
            ctx.fill();
        }

        function makeGradient(ctx, h, maxAmp, acc, sec, topAlpha, botAlpha) {
            var al = root.align;
            var g;
            if (al === "top") {
                g = ctx.createLinearGradient(0, 0, 0, maxAmp);
                g.addColorStop(0.0, Qt.rgba(sec.r, sec.g, sec.b, botAlpha));
                g.addColorStop(1.0, Qt.rgba(acc.r, acc.g, acc.b, topAlpha));
            } else if (al === "center") {
                g = ctx.createLinearGradient(0, (h - maxAmp) * 0.5, 0, (h + maxAmp) * 0.5);
                g.addColorStop(0.0, Qt.rgba(acc.r, acc.g, acc.b, topAlpha));
                g.addColorStop(0.5, Qt.rgba(sec.r, sec.g, sec.b, botAlpha));
                g.addColorStop(1.0, Qt.rgba(acc.r, acc.g, acc.b, topAlpha));
            } else {
                g = ctx.createLinearGradient(0, h - maxAmp, 0, h);
                g.addColorStop(0.0, Qt.rgba(acc.r, acc.g, acc.b, topAlpha));
                g.addColorStop(1.0, Qt.rgba(sec.r, sec.g, sec.b, botAlpha));
            }
            return g;
        }

        function traceSpline(ctx, pts) {
            ctx.moveTo(pts[0].x, pts[0].y);
            ctx.lineTo(pts[1].x, pts[1].y);
            for (var p = 1; p < pts.length - 2; p++) {
                var mx = (pts[p].x + pts[p + 1].x) * 0.5;
                var my = (pts[p].y + pts[p + 1].y) * 0.5;
                ctx.quadraticCurveTo(pts[p].x, pts[p].y, mx, my);
            }
            var last = pts[pts.length - 1];
            ctx.lineTo(last.x, last.y);
        }

        onPaint: {
            var ctx = getContext("2d");
            var w = width;
            var h = height;
            if (w <= 0 || h <= 0) return;
            ctx.clearRect(0, 0, w, h);

            var rawSeries = buildSeries();
            var n = rawSeries.length;
            if (n < 2) return;

            var maxAmp = h * root.maxHeightRatio;
            var acc = root.accentColor;
            var sec = root.secondaryColor;
            var fo = Math.max(0.02, Math.min(1.0, root.fillOpacity));
            var st = root.style;
            var al = root.align;

            // Compute normalized scaled array once
            var vals = new Array(n);
            var maxVal = 0.0;
            for (var idx = 0; idx < n; idx++) {
                var sv = clamp01(rawSeries[idx]);
                vals[idx] = sv;
                if (sv > maxVal) maxVal = sv;
            }
            if (root.invert) {
                var env = Math.min(1.0, maxVal * 5.0);
                for (var iv = 0; iv < n; iv++) {
                    vals[iv] = env * Math.max(0.04, 1.0 - vals[iv]);
                }
            }

            // Update floating peak-hold buffer when in "peaks" mode
            if (st === "peaks") {
                if (root._peaks.length !== n) {
                    root._peaks = new Array(n);
                    for (var p0 = 0; p0 < n; p0++) root._peaks[p0] = 0.0;
                }
                for (var pi = 0; pi < n; pi++) {
                    if (vals[pi] >= root._peaks[pi]) root._peaks[pi] = vals[pi];
                    else root._peaks[pi] = Math.max(vals[pi], root._peaks[pi] - 0.015);
                }
            }

            if (st === "bars" || st === "mirror" || st === "peaks") {
                var slotW = w / n;
                var gap = Math.max(1.0, Math.min(3.5, slotW * 0.28));
                var barW = Math.max(1.5, slotW - gap);
                var rad = Math.min(3.0, barW * 0.5);

                ctx.fillStyle = makeGradient(ctx, h, maxAmp, acc, sec, Math.min(0.95, fo * 2.2), Math.max(0.04, fo * 0.45));

                for (var i = 0; i < n; i++) {
                    var bh = vals[i] * maxAmp;
                    var bx = i * slotW + gap * 0.5;
                    if (bh >= 1.0) {
                        var by = (al === "top") ? 0 : ((al === "center") ? (h - bh) * 0.5 : (h - bh));
                        drawRoundRect(ctx, bx, by, barW, bh, rad);
                    }
                }

                if (st === "peaks") {
                    ctx.fillStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.98, Math.max(0.55, fo * 2.8)));
                    var capH = Math.max(1.8, Math.min(2.5, h * 0.06));
                    for (var pkIdx = 0; pkIdx < n; pkIdx++) {
                        var pAmp = root._peaks[pkIdx] * maxAmp;
                        if (pAmp < 1.5) continue;
                        var px = pkIdx * slotW + gap * 0.5;
                        if (al === "top") {
                            drawRoundRect(ctx, px, Math.min(h - capH, pAmp), barW, capH, 1.0);
                        } else if (al === "center") {
                            var halfP = pAmp * 0.5;
                            drawRoundRect(ctx, px, Math.max(0, h * 0.5 - halfP - capH), barW, capH, 1.0);
                            drawRoundRect(ctx, px, Math.min(h - capH, h * 0.5 + halfP), barW, capH, 1.0);
                        } else {
                            drawRoundRect(ctx, px, Math.max(0, h - pAmp - capH), barW, capH, 1.0);
                        }
                    }
                }
            } else if (st === "led") {
                var lSlotW = w / n;
                var lGap = Math.max(1.5, Math.min(3.5, lSlotW * 0.28));
                var lBarW = Math.max(2.0, lSlotW - lGap);
                var segH = h < 50 ? 2.5 : 3.5;
                var segGap = h < 50 ? 1.5 : 2.0;
                var step = segH + segGap;

                var bodyColor = Qt.rgba(sec.r, sec.g, sec.b, Math.min(0.90, fo * 1.9));
                var capColor = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.98, Math.max(0.55, fo * 2.8)));

                for (var li = 0; li < n; li++) {
                    var lamp = vals[li] * maxAmp;
                    if (lamp < segH) continue;
                    var lx = li * lSlotW + lGap * 0.5;
                    if (al === "center") {
                        var halfSpan = lamp * 0.5;
                        var halfSegs = Math.floor(halfSpan / step);
                        for (var s = 0; s < halfSegs; s++) {
                            ctx.fillStyle = (s === halfSegs - 1) ? capColor : bodyColor;
                            drawRoundRect(ctx, lx, h * 0.5 - (s + 1) * step + segGap * 0.5, lBarW, segH, 1.0);
                            drawRoundRect(ctx, lx, h * 0.5 + s * step + segGap * 0.5, lBarW, segH, 1.0);
                        }
                    } else {
                        var segCount = Math.floor(lamp / step);
                        for (var sc = 0; sc < segCount; sc++) {
                            ctx.fillStyle = (sc === segCount - 1) ? capColor : bodyColor;
                            var sy = (al === "top") ? (sc * step) : (h - (sc + 1) * step);
                            drawRoundRect(ctx, lx, sy, lBarW, segH, 1.0);
                        }
                    }
                }
            } else {
                // Smooth quadratic spline shared by "wave" and "line"
                var stepX = w / (n - 1);
                if (al === "center") {
                    var topPts = new Array(n + 2);
                    var botPts = new Array(n + 2);
                    var midY = h * 0.5;
                    topPts[0] = { x: 0, y: midY };
                    botPts[0] = { x: 0, y: midY };
                    for (var c = 0; c < n; c++) {
                        var halfAmp = vals[c] * maxAmp * 0.5;
                        topPts[c + 1] = { x: c * stepX, y: midY - halfAmp };
                        botPts[c + 1] = { x: c * stepX, y: midY + halfAmp };
                    }
                    topPts[n + 1] = { x: w, y: midY };
                    botPts[n + 1] = { x: w, y: midY };

                    if (st === "wave") {
                        ctx.beginPath();
                        traceSpline(ctx, topPts);
                        var revBot = reversed(botPts);
                        for (var b = 1; b < revBot.length - 1; b++) {
                            var bmx = (revBot[b].x + revBot[b + 1].x) * 0.5;
                            var bmy = (revBot[b].y + revBot[b + 1].y) * 0.5;
                            ctx.quadraticCurveTo(revBot[b].x, revBot[b].y, bmx, bmy);
                        }
                        ctx.lineTo(0, midY);
                        ctx.closePath();
                        ctx.fillStyle = makeGradient(ctx, h, maxAmp, acc, sec, fo, Math.max(0.04, fo * 0.35));
                        ctx.fill();
                    }

                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    if (st === "line") {
                        ctx.beginPath(); traceSpline(ctx, topPts);
                        ctx.lineWidth = 4.0; ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.60, fo * 0.9)); ctx.stroke();
                        ctx.beginPath(); traceSpline(ctx, botPts);
                        ctx.lineWidth = 4.0; ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.60, fo * 0.9)); ctx.stroke();
                    }
                    ctx.beginPath(); traceSpline(ctx, topPts);
                    ctx.lineWidth = (st === "line") ? 1.8 : 1.4;
                    ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.95, fo * 2.5));
                    ctx.stroke();

                    ctx.beginPath(); traceSpline(ctx, botPts);
                    ctx.lineWidth = (st === "line") ? 1.8 : 1.4;
                    ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.95, fo * 2.5));
                    ctx.stroke();
                } else {
                    var baseY = (al === "top") ? 0 : h;
                    var pts = new Array(n + 2);
                    pts[0] = { x: 0, y: baseY };
                    for (var k = 0; k < n; k++) {
                        var amp = vals[k] * maxAmp;
                        pts[k + 1] = { x: k * stepX, y: (al === "top") ? amp : (h - amp) };
                    }
                    pts[n + 1] = { x: w, y: baseY };

                    if (st === "wave") {
                        ctx.beginPath();
                        traceSpline(ctx, pts);
                        ctx.lineTo(w, baseY);
                        ctx.lineTo(0, baseY);
                        ctx.closePath();
                        ctx.fillStyle = makeGradient(ctx, h, maxAmp, acc, sec, fo, 0.02);
                        ctx.fill();

                        ctx.beginPath();
                        traceSpline(ctx, pts);
                        ctx.lineWidth = 1.5;
                        ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.90, fo * 2.4));
                        ctx.stroke();
                    } else {
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.beginPath();
                        traceSpline(ctx, pts);
                        ctx.lineWidth = 4.5;
                        ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.65, fo * 0.95));
                        ctx.stroke();

                        ctx.lineWidth = 1.8;
                        ctx.strokeStyle = Qt.rgba(acc.r, acc.g, acc.b, Math.min(0.95, fo * 2.8));
                        ctx.stroke();
                    }
                }
            }
        }
    }
}

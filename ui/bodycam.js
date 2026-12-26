/* Records what the player sees, without sound, and hands the clip to rolecad.app. */
(() => {
  const WIDTH = 1280, HEIGHT = 540, FPS = 15, BITS = 900_000, MAX_BYTES = 12 * 1024 * 1024;
  const badge = $("bodycam");
  let running = null; // the recording
  let clip = null;    // a finished clip that waits for its address
  let waiting = 0;

  const shader = (gl, type, source) => {
    const made = gl.createShader(type);
    gl.shaderSource(made, source);
    gl.compileShader(made);
    return made;
  };

  /** A canvas that shows the picture of the game. */
  function gameView(width, height) {
    const canvas = Object.assign(document.createElement("canvas"), { width, height });
    const gl = canvas.getContext("webgl", { alpha: false, antialias: false, depth: false });
    if (!gl) throw new Error("no WebGL");
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 0, 255]));
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    // FiveM puts the game's own picture into a texture that gets exactly this sequence.
    for (const mode of [gl.CLAMP_TO_EDGE, gl.MIRRORED_REPEAT, gl.REPEAT, gl.CLAMP_TO_EDGE]) gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, mode);
    const program = gl.createProgram();
    gl.attachShader(program, shader(gl, gl.VERTEX_SHADER, "attribute vec2 p; varying vec2 at; void main() { at = p; gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }"));
    gl.attachShader(program, shader(gl, gl.FRAGMENT_SHADER, "precision mediump float; varying vec2 at; uniform sampler2D game; void main() { gl_FragColor = vec4(texture2D(game, at).rgb, 1.0); }"));
    gl.bindAttribLocation(program, 0, "p");
    gl.linkProgram(program);
    gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    gl.viewport(0, 0, width, height);
    return { canvas, draw: () => gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4), free: () => gl.getExtension("WEBGL_lose_context")?.loseContext() };
  }

  function start({ seconds, callsign }) {
    if (running || clip) return tell("bodycam", { state: "busy" });
    try {
      const scale = Math.min(WIDTH / innerWidth, HEIGHT / innerHeight);
      const [width, height] = [innerWidth, innerHeight].map((size) => Math.round((size * scale) / 2) * 2);
      const game = gameView(width, height);
      const canvas = Object.assign(document.createElement("canvas"), { width, height });
      const context = canvas.getContext("2d", { alpha: false });
      const recorder = new MediaRecorder(canvas.captureStream(FPS), { mimeType: "video/webm;codecs=vp8", videoBitsPerSecond: BITS });
      const chunks = [], began = Date.now();
      const frame = () => {
        const passed = Math.floor((Date.now() - began) / 1000);
        if (passed >= seconds) return stop();
        game.draw();
        context.drawImage(game.canvas, 0, 0);
        const label = `${callsign}   ${new Date().toLocaleString("sv-SE")}`;
        context.font = "600 18px 'Segoe UI', sans-serif";
        context.fillStyle = "rgba(0, 0, 0, .55)";
        context.fillRect(12, 12, context.measureText(label).width + 20, 30);
        context.fillStyle = "#fff";
        context.fillText(label, 22, 33);
        badge.children[1].textContent = `REC ${String(Math.floor(passed / 60)).padStart(2, "0")}:${String(passed % 60).padStart(2, "0")}`;
      };
      recorder.ondataavailable = ({ data }) => { if (data.size) chunks.push(data); };
      recorder.onstop = () => {
        const blob = new Blob(chunks, { type: "video/webm" });
        // A double press is no evidence.
        if (Date.now() - began < 1000 || !blob.size) return;
        if (blob.size > MAX_BYTES) return tell("clipDone", { ok: false });
        clip = blob;
        waiting = setTimeout(() => done(false), 20_000);
        tell("clip");
      };
      running = { recorder, game, timer: 0 };
      frame();
      running.timer = setInterval(frame, 1000 / FPS);
      recorder.start(1000);
      badge.hidden = false;
      tell("bodycam", { state: "on" });
    } catch {
      stop();
      tell("bodycam", { state: "failed" });
    }
  }

  function stop() {
    if (!running) return;
    const { recorder, game, timer } = running;
    running = null;
    clearInterval(timer);
    if (recorder.state !== "inactive") recorder.stop();
    game.free();
    badge.hidden = true;
    tell("bodycam", { state: "off" });
  }

  function done(ok) {
    clearTimeout(waiting);
    clip = null;
    tell("clipDone", { ok });
  }

  messages.bodycam = (data) => (data.on ? start(data) : stop());
  /** The one-time address for the clip, or none when rolecad.app refused; the game has said why then. */
  messages.upload = async ({ url }) => {
    if (!clip) return;
    clearTimeout(waiting);
    if (!url) { clip = null; return; }
    const answer = await fetch(url, { method: "POST", headers: { "Content-Type": "video/webm" }, body: clip, signal: AbortSignal.timeout(120_000) }).catch(() => null);
    done(Boolean(answer?.ok));
  };
})();

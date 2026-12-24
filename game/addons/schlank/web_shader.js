// Shader erst übersetzen, wenn wirklich damit gezeichnet wird (steht vor dem Spiel im Kopf der Webseite, siehe schlank.gd).
// Godot lässt den Browser für jedes Material sofort vier Fassungen übersetzen, gezeichnet wird fast immer mit einer anderen, fünften:
// drei von vier Übersetzungen (je 0,05–0,3 s, das Bild steht so lange) sind umsonst. Hier merkt sich die Seite nur den Quelltext und
// beantwortet Godots Fragen danach (Namen der Uniforms); beim ersten echten Gebrauch wird übersetzt und alles Gemerkte nachgeholt.
// Ausschalten zum Vergleichen: ?lazy=0 an die Adresse hängen.
(() => {
  if (/[?&]lazy=0/.test(location.search) || typeof WebGL2RenderingContext === 'undefined') return
  const G = WebGL2RenderingContext.prototype, real = {}
  const LINK = 0x8B82, COMPILE = 0x8B81, UNIFORMS = 0x8B86
  const wrap = (name, f) => { if (!G[name]) return; const r = real[name] = G[name]; G[name] = function (...a) { return f(this, r, a) } }
  let now = null            // Programm in der Vorbereitung: gewählt, aber noch nicht übersetzt
  class Place { constructor(name) { this.name = name } }   // steht für den Ort eines Uniforms

  // Quelltexte platzsparend aufheben: ohne Kommentare und in Absätzen, die sich fast alle Shader teilen (sonst 50 MB, auf dem iPad zu viel)
  const known = new Map()
  const pack = src => src.replace(/\/\*[^]*?\*\/|\/\/[^\n]*/g, '').split('\n\n').map(part => {
    let t = known.get(part)
    if (t === undefined) { t = JSON.parse(JSON.stringify(part)); known.set(t, t) }   // echte Kopie, kein Verweis in den großen Text
    return t
  })
  const text = parts => parts.join('\n\n')

  // Namen aller Uniforms, wie getActiveUniform sie nennt; ob sie benutzt werden, ist egal (Godot fragt nur nach denen, die es kennt)
  const parse = sources => {
    const uniforms = new Map(), blocks = [], sizes = {}
    for (const s of sources) {
      for (const m of s.matchAll(/^[ \t]*#define[ \t]+(\w+)[ \t]+(\d+)u?[ \t]*$/gm)) sizes[m[1]] = +m[2]
      for (const m of s.matchAll(/\buniform\s+(?:(?:highp|mediump|lowp)\s+)?\w+(?:\s*\[\s*(\w+)\s*\])?\s+(\w+)\s*(?:\[\s*(\w+)\s*\])?\s*[;=]/g)) {
        const size = m[1] || m[3], n = size ? (+size || sizes[size] || 64) : 0
        if (!uniforms.has(m[2])) uniforms.set(m[2], { name: m[2] + (n ? '[0]' : ''), size: n || 1, type: 0x1404 })
      }
      for (const m of s.matchAll(/\buniform\s+(\w+)\s*\{/g)) if (!blocks.includes(m[1])) blocks.push(m[1])
    }
    return JSON.parse(JSON.stringify({ uniforms: [...uniforms.values()], blocks }))   // Kopie: Teiltexte hielten sonst den ganzen Quelltext fest
  }

  // jetzt wirklich
  const build = (gl, p) => {
    const z = p.lazy
    if (!z) return
    p.lazy = null
    if (now === p) now = null
    for (const [type, src] of z.shaders) {
      const s = real.createShader.call(gl, type)
      real.shaderSource.call(gl, s, text(src))
      real.compileShader.call(gl, s)
      real.attachShader.call(gl, p, s)
      z.made.push(s)
    }
    real.linkProgram.call(gl, p)
    if (!real.getProgramParameter.call(gl, p, LINK)) {
      console.error('Shader: ' + z.made.map(s => gl.getShaderInfoLog(s)).join('\n') + real.getProgramInfoLog.call(gl, p))
    }
    z.made.forEach(s => real.deleteShader.call(gl, s))
    // Emscripten merkt sich die Orte der Uniforms am Programm
    const at = p.uniformLocsById
    for (const id in at) if (at[id] instanceof Place) at[id] = real.getUniformLocation.call(gl, p, at[id].name)
    for (const [name, slot] of z.bound) {
      const i = real.getUniformBlockIndex.call(gl, p, name)
      if (i !== 0xFFFFFFFF) real.uniformBlockBinding.call(gl, p, i, slot)
    }
    if (z.set.length) {
      const before = gl.getParameter(gl.CURRENT_PROGRAM)
      real.useProgram.call(gl, p)
      for (const [f, a] of z.set) f.call(gl, real.getUniformLocation.call(gl, p, a[0].name), ...a.slice(1))
      real.useProgram.call(gl, before)
    }
  }
  const info = p => p.lazy.info || (p.lazy.info = parse(p.lazy.shaders.map(s => text(s[1]))))

  wrap('createShader', (gl, r, a) => { const s = r.apply(gl, a); if (s) s.kind = a[0]; return s })
  wrap('shaderSource', (gl, r, [s, src]) => { s.text = pack(src) })
  wrap('compileShader', () => {})
  wrap('getShaderParameter', (gl, r, a) => a[1] === COMPILE ? true : r.apply(gl, a))
  wrap('attachShader', (gl, r, [p, s]) => {
    p.lazy = p.lazy || { shaders: [], made: [], set: [], bound: new Map(), used: false, info: null }
    p.lazy.shaders.push([s.kind, s.text])
  })
  wrap('detachShader', (gl, r, a) => { if (real.getAttachedShaders.call(gl, a[0]).includes(a[1])) r.apply(gl, a) })
  for (const name of ['getAttachedShaders', 'deleteShader']) real[name] = G[name]
  wrap('linkProgram', (gl, r, a) => { if (!a[0].lazy) r.apply(gl, a) })
  wrap('getProgramInfoLog', (gl, r, a) => a[0].lazy ? '' : r.apply(gl, a))
  wrap('getProgramParameter', (gl, r, a) => {
    const p = a[0]
    if (p && p.lazy) {
      if (a[1] === LINK) return true
      if (a[1] === UNIFORMS) return info(p).uniforms.length
      build(gl, p)
    }
    return r.apply(gl, a)
  })
  wrap('getActiveUniform', (gl, r, a) => a[0].lazy ? info(a[0]).uniforms[a[1]] : r.apply(gl, a))
  wrap('getUniformLocation', (gl, r, a) => a[0].lazy ? new Place(a[1]) : r.apply(gl, a))
  wrap('getUniformBlockIndex', (gl, r, a) => {
    if (!a[0].lazy) return r.apply(gl, a)
    const i = info(a[0]).blocks.indexOf(a[1])
    return i < 0 ? 0xFFFFFFFF : i
  })
  wrap('uniformBlockBinding', (gl, r, a) => { if (a[0].lazy) a[0].lazy.bound.set(info(a[0]).blocks[a[1]], a[2]); else r.apply(gl, a) })
  for (const name of ['getAttribLocation', 'getActiveAttrib', 'getUniformIndices', 'getActiveUniforms', 'getActiveUniformBlockParameter',
    'getActiveUniformBlockName', 'validateProgram', 'getTransformFeedbackVarying', 'getFragDataLocation', 'getUniform'])
    wrap(name, (gl, r, a) => { build(gl, a[0]); return r.apply(gl, a) })
  // Godot wählt ein Programm einmal gleich nach dem Übersetzen (Texturplätze eintragen), danach nur noch zum Zeichnen
  // Ab hier in jedem Bild tausendmal gerufen: ohne neue Listen, und nur ein Vergleich, wenn nichts vorbereitet wird
  const quick = (name, f) => {
    const r = real[name] = G[name]
    if (r) G[name] = function () { if (now !== null) f(this, r, arguments); else r.apply(this, arguments) }
  }
  const use = real.useProgram = G.useProgram
  G.useProgram = function (p) {
    now = null
    if (p && p.lazy) {
      if (!p.lazy.used) { p.lazy.used = true; now = p; return }
      build(this, p)
    }
    use.call(this, p)
  }
  const names = []
  for (const n in G) if (/^uniform(Matrix)?[1-4]/.test(n)) names.push(n)   // auch geerbte
  for (const name of names)
    quick(name, (gl, r, a) => {
      if (!(a[0] instanceof Place)) return r.apply(gl, a)
      a = [...a]
      const v = a.findIndex(x => ArrayBuffer.isView(x))   // (ort, …, speicher, von, anzahl): nur den gemeinten Ausschnitt aufheben
      if (v > 0) a = [...a.slice(0, v), a[v].slice(a[v + 1] || 0, a[v + 2] ? (a[v + 1] || 0) + a[v + 2] : undefined)]
      now.lazy.set.push([r, a])
    })
  for (const name of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements', 'beginTransformFeedback'])
    quick(name, (gl, r, a) => { const p = now; build(gl, p); use.call(gl, p); r.apply(gl, a) })
})()

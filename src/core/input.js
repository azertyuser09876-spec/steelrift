// Entrees : clavier (AZERTY + QWERTY + fleches), souris, et manette tactile.

export const input = {
  keys: new Set(),
  axis: { x: 0, y: 0 },
  stick: { x: 0, y: 0, active: false },
  aim: { x: 0, y: 0, active: false, fresh: false },
  mouse: { x: 0, y: 0, down: false, right: false },
  pressed: new Set(),
  typing: false,
  touch: false
}

const MOVE = {
  up: ['keyw', 'keyz', 'arrowup'],
  down: ['keys', 'arrowdown'],
  left: ['keya', 'keyq', 'arrowleft'],
  right: ['keyd', 'arrowright']
}

const held = dirs => dirs.some(c => input.keys.has(c))

export function initInput(canvas, onKey) {
  addEventListener('keydown', e => {
    const code = e.code.toLowerCase()
    if (input.typing) {
      if (code === 'escape' || code === 'enter') onKey(code, e)
      return
    }
    if (!e.repeat) {
      input.pressed.add(code)
      onKey(code, e)
    }
    input.keys.add(code)
    if (code.startsWith('arrow') || code === 'space' || code === 'tab') e.preventDefault()
  })

  addEventListener('keyup', e => input.keys.delete(e.code.toLowerCase()))
  addEventListener('blur', () => input.keys.clear())

  canvas.addEventListener('contextmenu', e => e.preventDefault())

  canvas.addEventListener('pointermove', e => {
    const r = canvas.getBoundingClientRect()
    input.mouse.x = e.clientX - r.left
    input.mouse.y = e.clientY - r.top
  })

  canvas.addEventListener('pointerdown', e => {
    if (e.pointerType === 'touch') {
      input.touch = true
      return
    }
    const r = canvas.getBoundingClientRect()
    input.mouse.x = e.clientX - r.left
    input.mouse.y = e.clientY - r.top
    if (e.button === 0) input.mouse.down = true
    if (e.button === 2) input.mouse.right = true
  })

  addEventListener('pointerup', e => {
    if (e.button === 0) input.mouse.down = false
    if (e.button === 2) input.mouse.right = false
  })

  addEventListener('touchstart', () => { input.touch = true }, { passive: true, once: true })
}

export function updateAxis() {
  if (input.stick.active) {
    input.axis.x = input.stick.x
    input.axis.y = input.stick.y
    return
  }
  let x = (held(MOVE.right) ? 1 : 0) - (held(MOVE.left) ? 1 : 0)
  let y = (held(MOVE.down) ? 1 : 0) - (held(MOVE.up) ? 1 : 0)
  if (x && y) {
    const inv = Math.SQRT1_2
    x *= inv
    y *= inv
  }
  input.axis.x = x
  input.axis.y = y
}

export function consume(code) {
  if (input.pressed.has(code)) {
    input.pressed.delete(code)
    return true
  }
  return false
}

export function endFrame() {
  input.pressed.clear()
}

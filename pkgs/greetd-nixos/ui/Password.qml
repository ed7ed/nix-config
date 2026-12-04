import QtQuick

QtObject {
  id: password

  property bool editable: false
  property string text: ""
  property bool failed: false
  property bool revealed: false

  function actionForKey(key, modifiers, text, isAutoRepeat, fieldVisible, layoutCount) {
    const extraModifiers = modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)
    const backtab = key === Qt.Key_Backtab || (key === Qt.Key_Tab && (modifiers & Qt.ShiftModifier))
    if (backtab && !extraModifiers) {
      return !isAutoRepeat && fieldVisible && layoutCount > 1 ? "nextLayout" : "ignore"
    }
    if (key === Qt.Key_Tab && !extraModifiers) {
      return "ignore"
    }
    if (key === Qt.Key_F8 && (modifiers & Qt.AltModifier) && !(modifiers & (Qt.ControlModifier | Qt.MetaModifier))) {
      return !isAutoRepeat && fieldVisible ? "reveal" : "ignore"
    }
    if (key === Qt.Key_Escape || text === "\x1b") {
      return "dismiss"
    }
    if (key === Qt.Key_Return || key === Qt.Key_Enter || text === "\n" || text === "\r") {
      return "submit"
    }
    if (key === Qt.Key_Backspace || key === Qt.Key_Delete || text === "\x7f") {
      return "removeLast"
    }
    if (text === "\x15" || text === "\x17" || text === "\x03" || text === "\x04") {
      return "clear"
    }
    return "append"
  }

  function append(typed) {
    const kept = typed.replace(/[\x00-\x1f\x7f-\x9f]/g, "")
    if (!editable || kept === "") return
    text += kept
    failed = false
  }

  function removeLast() {
    if (!editable) return
    const characters = [...text]
    characters.pop()
    text = characters.join("")
  }

  function clear() {
    if (!editable) return
    text = ""
  }

  function take() {
    const taken = text
    text = ""
    failed = false
    revealed = false
    return taken
  }
}

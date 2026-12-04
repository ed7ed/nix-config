import QtQuick
import Quickshell
import Quickshell.Wayland

// One screen of the login splash styled after nixos-plymouth-theme:
// centered pixel-art nixos logo, plain "Enter Password" prompt / centered "*"
// password bullets / percentage progress 40px below it, and keyboard layout
// switcher in the bottom-right corner when multiple layouts are configured.
PanelWindow {
  id: window

  required property var shell
  readonly property var colors: shell.colors
  readonly property Password password: shell.password
  readonly property Layouts layouts: shell.layouts
  readonly property bool passwordVisible: window.shell.phase === "password"

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  WlrLayershell.namespace: "greetd-nixos"
  color: colors.background

  FontLoader {
    id: uiFont
    source: Quickshell.env("GREETER_FONT") ?? ""
  }

  MouseArea {
    id: pointer

    property point last: Qt.point(NaN, NaN)
    property bool moved: false
    readonly property bool interactive: window.passwordVisible && window.layouts.count > 1

    anchors.fill: parent
    acceptedButtons: Qt.NoButton
    hoverEnabled: true
    cursorShape: interactive && moved ? Qt.ArrowCursor : Qt.BlankCursor
    onPositionChanged: mouse => {
      if (interactive && !isNaN(last.x) && (mouse.x !== last.x || mouse.y !== last.y)) moved = true
      last = Qt.point(mouse.x, mouse.y)
    }
    onMovedChanged: if (moved) window.shell.showPointer()
  }

  onPasswordVisibleChanged: if (!passwordVisible) {
    pointer.moved = false
    reveal(false)
  }

  function reveal(shown) {
    password.revealed = shown && passwordVisible
  }

  Logo {
    id: logo
    anchors.centerIn: parent
    width: Math.min(implicitWidth > 0 ? implicitWidth : 384, parent.width - 80)
    height: implicitWidth > 0 ? Math.round(width * implicitHeight / implicitWidth) : 125
  }

  // Prompt area: 40px below the logo, matching nixos-plymouth-theme's prompt_y.
  Item {
    id: promptArea
    readonly property int bulletCount: Math.min(21, [...window.password.text].length)
    readonly property color promptColor: window.password.failed ? window.colors.error : window.colors.foreground

    x: 40
    y: logo.y + logo.height + 40
    width: parent.width - 80
    height: Math.max(placeholder.implicitHeight, 24)

    Text {
      id: placeholder
      visible: window.passwordVisible && promptArea.bulletCount === 0
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      text: window.shell.promptText ?? "Enter Password"
      textFormat: Text.PlainText
      font.family: uiFont.name
      font.pixelSize: 16
      color: promptArea.promptColor
    }

    Row {
      visible: window.passwordVisible && promptArea.bulletCount > 0 && !window.password.revealed && !(window.shell.echoInput ?? false)
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      spacing: 5

      Repeater {
        model: promptArea.bulletCount

        Text {
          width: 7
          horizontalAlignment: Text.AlignHCenter
          text: "*"
          textFormat: Text.PlainText
          font.family: uiFont.name
          font.pixelSize: 16
          color: window.colors.foreground
        }
      }
    }

    Text {
      visible: window.passwordVisible && promptArea.bulletCount > 0 && (window.password.revealed || (window.shell.echoInput ?? false))
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, parent.width)
      text: window.password.text
      textFormat: Text.PlainText
      elide: Text.ElideLeft
      font.family: uiFont.name
      font.pixelSize: 16
      color: window.colors.foreground
    }

    Text {
      visible: window.shell.phase === "progress"
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      text: Math.floor(window.shell.progress * 100) + "%"
      textFormat: Text.PlainText
      font.family: uiFont.name
      font.pixelSize: 16
      color: window.colors.foreground
    }
  }

  Item {
    id: layoutIndicator
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: 32
    width: toggle.width
    height: toggle.height
    visible: window.passwordVisible && window.layouts.count > 1

    property color tint: window.colors.foreground

    ColorAnimation {
      id: layoutFlash
      target: layoutIndicator
      property: "tint"
      from: window.colors.accent
      to: window.colors.foreground
      duration: 450
      easing.type: Easing.OutQuad
    }

    Connections {
      target: window.layouts
      function onIndexChanged() {
        if (window.passwordVisible) layoutFlash.restart()
      }
    }

    Row {
      id: toggle
      spacing: 10

      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: window.layouts.label
        textFormat: Text.PlainText
        font.family: uiFont.name
        font.pixelSize: 15
        color: layoutIndicator.tint
      }

      Keyboard {
        anchors.verticalCenter: parent.verticalCenter
        height: 14
        color: layoutIndicator.tint
      }
    }

    MouseArea {
      anchors.fill: parent
      anchors.margins: -8
      onClicked: window.layouts.next()
    }
  }

  Text {
    visible: text !== ""
    x: (parent.width - width) / 2
    y: promptArea.y + promptArea.height + 24
    width: Math.min(implicitWidth, parent.width - 80)
    text: window.shell.message ?? ""
    textFormat: Text.PlainText
    elide: Text.ElideRight
    font.family: uiFont.name
    font.pixelSize: 15
    color: window.colors.foreground
  }

  TextInput {
    width: 1
    height: 1
    opacity: 0
    focus: true
    echoMode: TextInput.Password

    onTextChanged: {
      if (text === "") return
      window.password.append(text)
      text = ""
    }

    Keys.onReleased: event => {
      if ((event.key === Qt.Key_F8 || event.key === Qt.Key_Alt) && !event.isAutoRepeat && window.password.revealed) {
        window.reveal(false)
      }
    }
    Keys.onPressed: event => {
      event.accepted = true
      const action = window.password.actionForKey(
        event.key, event.modifiers, event.text, event.isAutoRepeat,
        window.passwordVisible, window.layouts.count
      )
      if (action === "nextLayout") {
        window.layouts.next()
      } else if (action === "reveal") {
        window.reveal(true)
      } else if (action === "dismiss") {
        window.shell.dismiss()
      } else if (action === "submit") {
        window.shell.submit()
      } else if (action === "removeLast") {
        window.password.removeLast()
      } else if (action === "clear") {
        window.password.clear()
      } else if (action === "append") {
        window.password.append(event.text)
      }
    }
  }
}

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

// Login screen styled after nixos-plymouth-theme: greetd runs it as the
// greeter user under a minimal wayland compositor (hyprland with greeter.lua
// by default) with the nixos logo and password prompt for the configured user.
// greetd authenticates via pam and launches the session.
ShellRoot {
  id: root

  readonly property string user: Quickshell.env("GREETER_USER") ?? ""
  readonly property var session: ((Quickshell.env("GREETER_SESSION") ?? "").trim() || "hyprland").split(/\s+/)
  readonly property bool isHyprland: (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "") !== ""

  // password: the prompt. progress: while greetd checks it and starts the
  // session.
  property string phase: "password"
  readonly property Password password: Password {
    editable: root.phase === "password"
  }
  property real progress: 0
  property string pending: ""
  property bool hasPendingInitial: false
  property bool sessionActive: false
  property string promptText: "Enter Password"
  property bool echoInput: false
  property string message: ""

  readonly property Layouts layouts: Layouts {
    layout: Quickshell.env("GREETER_SPLASH_XKBLAYOUT") ?? ""
    variant: Quickshell.env("GREETER_SPLASH_XKBVARIANT") ?? ""
    onIndexChanged: {
      if (!root.isHyprland) return
      switchLayout.command = ["hyprctl", "switchxkblayout", "all", String(index)]
      switchLayout.running = true
    }
  }

  Process {
    id: switchLayout
  }

  readonly property var colors: theme.colors

  function resetSessionState() {
    pending = ""
    hasPendingInitial = false
    sessionActive = false
    promptText = "Enter Password"
    echoInput = false
  }

  function dismiss() {
    password.clear()
    if (sessionActive) {
      Greetd.cancelSession()
      resetSessionState()
      phase = "password"
      fakeProgress.stop()
      progress = 0
    }
    message = ""
  }

  function submit() {
    if (phase !== "password") return
    phase = "progress"
    fakeProgress.restart()
    if (!sessionActive) {
      pending = password.take()
      hasPendingInitial = true
      sessionActive = true
      Greetd.createSession(user)
    } else {
      Greetd.respond(password.take())
    }
  }

  function showPointer() {
    if (!isHyprland) return
    pointerOn.running = true
  }

  Process {
    id: pointerOn
    command: ["hyprctl", "eval", "hl.config({ cursor = { invisible = false } })"]
  }

  function refuse() {
    resetSessionState()
    password.failed = true
    phase = "password"
    fakeProgress.stop()
    progress = 0
  }

  Connections {
    target: Greetd

    function onAuthMessage(message, error, responseRequired, echoResponse) {
      if (!responseRequired) {
        if (message !== "") root.message = message
        return
      }
      if (root.hasPendingInitial) {
        const resp = root.pending
        root.pending = ""
        root.hasPendingInitial = false
        if (resp === "") {
          Greetd.cancelSession()
          root.refuse()
          return
        }
        Greetd.respond(resp)
        return
      }
      root.phase = "password"
      fakeProgress.stop()
      root.progress = 0
      root.promptText = (message || "").replace(/:\s*$/, "") || "Enter Response"
      root.echoInput = echoResponse
      root.message = error ? message : ""
    }

    function onReadyToLaunch() {
      root.resetSessionState()
      Greetd.launch(root.session, [], true)
    }

    function onAuthFailure(message) {
      root.refuse()
    }

    function onError(error) {
      console.warn("greetd:", error)
      root.refuse()
    }
  }

  SplashColors {
    id: theme
    path: Quickshell.env("GREETER_COLORS_PATH") ?? "/etc/greetd/colors"
  }

  NumberAnimation {
    id: fakeProgress
    target: root
    property: "progress"
    from: 0
    to: 0.7
    duration: 15000
    easing.type: Easing.OutQuad
  }

  Variants {
    model: Quickshell.screens

    Splash {
      required property var modelData
      screen: modelData
      shell: root
    }
  }
}

import QtQuick

// Matches the nixos plymouth theme logo (logo.png alongside the qml files).
// smooth: false keeps the pixel-art wordmark crisp on hidpi displays.
Item {
  id: logo

  implicitWidth: image.sourceSize.width
  implicitHeight: image.sourceSize.height

  Image {
    id: image
    anchors.fill: parent
    source: "logo.png"
    fillMode: Image.PreserveAspectFit
    smooth: false
  }
}

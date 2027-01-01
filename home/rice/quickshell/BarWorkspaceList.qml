import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs

ColumnLayout {
  id: workspaceStack
  required property var shell
  // Framed: space down to the clock. Crowded workspaces show fewer icons
  // before the list would run into it.
  property real available: 0
  readonly property int iconLimit: {
    if (!Theme.framed) return 5;
    for (const limit of [5, 3, 2])
      if (listHeight(limit) <= available) return limit;
    return 1;
  }
  function listHeight(limit) {
    return shell.workspaceEntries.reduce((sum, workspace) => sum + shell.workspaceCellHeight(workspace.id, limit) + spacing, 0);
  }

  spacing: Theme.framed ? 4 : 7

  Repeater {
    model: shell.workspaceEntries
    Rectangle {
      id: workspaceCell
      required property var modelData
      readonly property var clients: shell.workspaceClientList(modelData.id, workspaceStack.iconLimit)
      readonly property bool dragTarget: shell.workspaceDragTarget === modelData.id
      readonly property bool active: Theme.framed && WorkspaceState.shownSpecial !== ""
        ? WorkspaceState.shownSpecial === modelData.name
        : Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === modelData.id
      readonly property bool dropActive: dragTarget && shell.workspaceDragClient !== null

      Layout.fillWidth: true
      implicitHeight: shell.workspaceCellHeight(modelData.id, workspaceStack.iconLimit)
      radius: Theme.framed ? 12 : 18
      color: dragTarget ? Theme.accentSoft : (active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, clients.length > 0 ? (Theme.framed ? 0.05 : 0.08) : (Theme.framed ? 0 : 0.02)))
      border.color: dragTarget || (active && !Theme.framed) ? Theme.accent : "transparent"
      border.width: 1
      scale: dragTarget ? 1.06 : 1

      Behavior on implicitHeight { enabled: Theme.framed; NumberAnimation { duration: Theme.motionMedium; easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
      Behavior on border.color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: shell.openWorkspace(workspaceCell.modelData.id)
      }

      Rectangle {
        visible: workspaceCell.dropActive
        anchors.centerIn: parent
        width: 22
        height: 22
        radius: 11
        color: Theme.accent
        opacity: 0.92
        z: 3
        Text {
          anchors.centerIn: parent
          text: "󰁅"
          color: Theme.background
          font.family: Theme.fontIcon
          font.pixelSize: 13
          font.bold: true
        }
      }

      Rectangle {
        visible: workspaceCell.dropActive
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: Math.min(parent.height - 14, 42)
        radius: 2
        color: Theme.accent
        z: 3
      }

      Column {
        visible: workspaceCell.clients.length > 0
        anchors.centerIn: Theme.framed ? undefined : parent
        anchors.horizontalCenter: Theme.framed ? parent.horizontalCenter : undefined
        anchors.top: Theme.framed ? parent.top : undefined
        anchors.topMargin: 20
        spacing: Theme.framed ? 2 : 6

        Repeater {
          model: workspaceCell.clients
          Item {
            id: clientBubble
            required property var modelData
            property real pressStackY: 0
            property bool draggingWorkspaceClient: false

            width: Theme.framed ? 26 : 30
            height: width
            scale: draggingWorkspaceClient ? 1.10 : (clientMouse.containsMouse ? 1.06 : 1)
            opacity: draggingWorkspaceClient ? 0.82 : 1

            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Rectangle {
              anchors.fill: parent
              radius: width / 2
              color: clientMouse.containsMouse || clientBubble.draggingWorkspaceClient ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
              border.color: clientMouse.containsMouse || clientBubble.draggingWorkspaceClient ? Theme.border : "transparent"
              border.width: 1
            }
            IconImage {
              anchors.centerIn: parent
              implicitSize: shell.appIconSizeForClient(clientBubble.modelData, Theme.framed ? 22 : 24)
              source: shell.appIconSourceForClient(clientBubble.modelData)
            }
            MouseArea {
              id: clientMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: pressed || clientBubble.draggingWorkspaceClient ? Qt.ClosedHandCursor : Qt.PointingHandCursor
              onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                  Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.close({ window = \"address:" + clientBubble.modelData.address + "\" })"]);
                  mouse.accepted = true;
                  return;
                }
              }
              onPressed: mouse => {
                if (mouse.button !== Qt.LeftButton) return;
                clientBubble.pressStackY = mapToItem(workspaceStack, mouse.x, mouse.y).y;
                clientBubble.draggingWorkspaceClient = false;
                shell.clearWorkspaceInteraction();
              }
              onPositionChanged: mouse => {
                if (!pressed) return;
                const point = mapToItem(workspaceStack, mouse.x, mouse.y);
                if (!clientBubble.draggingWorkspaceClient && Math.abs(point.y - clientBubble.pressStackY) < 8) return;
                clientBubble.draggingWorkspaceClient = true;
                shell.workspaceDragClient = clientBubble.modelData;
                shell.workspaceDragTarget = shell.workspaceIdAtY(point.y, workspaceStack.iconLimit, workspaceStack.spacing);
              }
              onReleased: mouse => {
                if (mouse.button !== Qt.LeftButton) return;
                const point = mapToItem(workspaceStack, mouse.x, mouse.y);
                const target = shell.workspaceIdAtY(point.y, workspaceStack.iconLimit, workspaceStack.spacing);
                if (clientBubble.draggingWorkspaceClient) {
                  if (target !== 0)
                    shell.moveWorkspaceClient(clientBubble.modelData, target);
                  else
                    shell.clearWorkspaceInteraction();
                } else {
                  shell.clearWorkspaceInteraction();
                  shell.openWorkspace(workspaceCell.modelData.id);
                }
                clientBubble.draggingWorkspaceClient = false;
              }
              onCanceled: {
                clientBubble.draggingWorkspaceClient = false;
                shell.clearWorkspaceInteraction();
              }
            }
          }
        }

        Rectangle {
          visible: shell.workspaceBarClients(workspaceCell.modelData.id).length > workspaceCell.clients.length
          width: Theme.framed ? 26 : 28
          height: Theme.framed ? 16 : 20
          radius: height / 2
          color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
          border.color: Theme.border
          border.width: 1
          Text {
            anchors.centerIn: parent
            text: "+" + (shell.workspaceBarClients(workspaceCell.modelData.id).length - workspaceCell.clients.length)
            color: Theme.accent
            font.family: Theme.fontSans
            font.pixelSize: 10
            font.bold: true
          }
        }
      }

      // The key that opens the workspace: Alt and this digit, or Alt and the
      // letter for the special ones.
      Text {
        visible: Theme.framed
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: workspaceCell.clients.length > 0 ? 4 : (parent.height - height) / 2
        text: shell.workspaceKeyLabel(workspaceCell.modelData.id)
        color: workspaceCell.active ? Theme.accent : Theme.muted
        opacity: workspaceCell.active || workspaceCell.clients.length > 0 ? 1 : 0.5
        font.family: Theme.fontSans
        font.pixelSize: 11
        font.weight: Font.DemiBold
      }

      Rectangle {
        visible: !Theme.framed && workspaceCell.clients.length === 0
        anchors.centerIn: parent
        width: 7
        height: 7
        radius: 4
        color: workspaceCell.active ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.28)
      }
    }
  }
}

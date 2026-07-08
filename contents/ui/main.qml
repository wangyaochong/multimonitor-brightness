import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    property var monitors: []
    property bool loading: true
    property string helperDir: "/home/wyc/.local/share/plasma/plasmoids/org.kde.plasma.multimonitor-brightness/contents/helper"

    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 10
    toolTipMainText: Plasmoid.title
    toolTipSubText: monitors.length + " monitors"

    Plasmoid.icon: "video-display-brightness"
    Plasmoid.title: i18n("Multi-Monitor Brightness")
    Plasmoid.status: PlasmaCore.Types.ActiveStatus

    function refreshMonitors() {
        root.loading = true;
        var cmd = "python3 " + helperDir + "/monitor_detect.py";
        detectSource.connectedSources = detectSource.connectedSources.concat(cmd);
    }

    compactRepresentation: PC3.ToolButton {
        icon.name: "video-display-brightness"
        display: QQC2.AbstractButton.IconOnly
        onClicked: root.expanded = !root.expanded

        PC3.ToolTip.text: root.toolTipMainText + "\n" + root.toolTipSubText
        PC3.ToolTip.visible: hovered
        PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    fullRepresentation: ColumnLayout {
        id: fullRep
        Layout.minimumWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * 28

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing

            PC3.Label {
                text: Plasmoid.title
                font.bold: true
                font.pointSize: Kirigami.Theme.defaultFont.pointSize + 1
            }

            Item { Layout.fillWidth: true }

            PC3.ToolButton {
                icon.name: "view-refresh"
                display: QQC2.AbstractButton.IconOnly
                onClicked: root.refreshMonitors()
                PC3.ToolTip.text: "Refresh monitor list"
                PC3.ToolTip.visible: hovered
                PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }

        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ListView {
                id: monitorList
                model: monitors
                spacing: Kirigami.Units.smallSpacing

                delegate: ColumnLayout {
                    width: monitorList.width
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing

                        Kirigami.Icon {
                            source: "video-display"
                            implicitWidth: Kirigami.Units.iconSizes.smallMedium
                            implicitHeight: Kirigami.Units.iconSizes.smallMedium
                        }

                        PC3.Label {
                            text: modelData.label
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        PC3.Label {
                            text: Math.round(brightnessSlider.displayValue * 100) + "%"
                            font.family: "monospace"
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    PC3.Slider {
                        id: brightnessSlider
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        from: 0.05
                        to: 1.0
                        stepSize: 0.05
                        value: modelData.brightness

                        property string monId: modelData.id
                        property real displayValue: value
                        property Timer debounceTimer: Timer {
                            interval: 500
                            onTriggered: {
                                var cmd = "python3 " + root.helperDir + "/monitor_set.py" +
                                          " --id " + brightnessSlider.monId + " --value " + brightnessSlider.value;
                                setSource.connectedSources = setSource.connectedSources.concat(cmd);
                            }
                        }

                        onMoved: {
                            displayValue = value;
                            debounceTimer.restart();
                        }
                    }

                    Kirigami.Separator {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        visible: index < monitors.length - 1
                    }
                }
            }
        }

        PC3.Label {
            visible: monitors.length === 0 && !root.loading
            text: "No monitors detected.\nMake sure xrandr is available."
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
        }

        PC3.BusyIndicator {
            visible: root.loading
            running: root.loading
            Layout.alignment: Qt.AlignHCenter
        }
    }

    Plasma5Support.DataSource {
        id: detectSource
        engine: "executable"
        connectedSources: []
        onNewData: function(source, data) {
            connectedSources = connectedSources.filter(s => s !== source);
            if (data["exit code"] !== 0) {
                console.error("refresh error:", data.stderr);
                root.loading = false;
                return;
            }
            try {
                var result = JSON.parse(data.stdout);
                var newMonitors = [];
                for (var i = 0; i < result.length; i++) {
                    var m = result[i];
                    var existing = null;
                    for (var j = 0; j < monitors.length; j++) {
                        if (monitors[j].id === m.id) {
                            existing = monitors[j];
                            break;
                        }
                    }
                    newMonitors.push({
                        id: m.id,
                        label: m.label,
                        brightness: existing ? existing.brightness : m.brightness
                    });
                }
                monitors = newMonitors;
            } catch(e) {
                console.error("parse error:", e, data.stdout);
            }
            root.loading = false;
        }
    }

    Plasma5Support.DataSource {
        id: setSource
        engine: "executable"
        connectedSources: []
        onNewData: function(source, data) {
            connectedSources = connectedSources.filter(s => s !== source);
            if (data["exit code"] !== 0) {
                console.error("set brightness error:", data.stderr);
                return;
            }
            try {
                var result = JSON.parse(data.stdout);
                var updated = [];
                for (var i = 0; i < monitors.length; i++) {
                    if (monitors[i].id === result.id) {
                        updated.push({
                            id: monitors[i].id,
                            label: monitors[i].label,
                            brightness: result.brightness
                        });
                    } else {
                        updated.push(monitors[i]);
                    }
                }
                monitors = updated;
            } catch(e) {
                console.error("set brightness parse error:", e);
            }
        }
    }

    Component.onCompleted: refreshMonitors()
}

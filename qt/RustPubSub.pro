# Main configuration
TEMPLATE = app
TARGET = RustPubSub
QT += network declarative
CONFIG += qt quick qml

# Source files
SOURCES += \
    src/main.cpp \
    src/socketclient.cpp \
    src/redismodel.cpp

HEADERS += \
    src/socketclient.h \
    src/redismodel.h

# QML deployment
folder_01.source = qml/RustPubSub
folder_01.target = qml
DEPLOYMENTFOLDERS = folder_01

# QML import path for Qt Creator
QML_IMPORT_PATH = qml/RustPubSub

# Required for deployment
include(qmlapplicationviewer/qmlapplicationviewer.pri)
qtcAddDeployment()

# Rust build
rust_build.target = pubsub_arm
rust_build.commands = cd $$PWD/../rust && \
    unset CC CXX AR LD CFLAGS CXXFLAGS LDFLAGS && \
    PATH=/usr/local/bin:/usr/bin:/bin:/home/mpw/.cargo/bin && \
    cargo build --target=armv7-unknown-linux-musleabihf --release && \
    cp target/armv7-unknown-linux-musleabihf/release/pubsub $$OUT_PWD/pubsub_arm


QMAKE_EXTRA_TARGETS += rust_build
PRE_TARGETDEPS += pubsub_arm

# Install the Rust binary
rust_binary.files = pubsub_arm
rust_binary.path = /opt/RustPubSub/bin
INSTALLS += rust_binary

# Debian packaging files
OTHER_FILES += \
    qtc_packaging/debian_harmattan/README \
    qtc_packaging/debian_harmattan/manifest.aegis \
    qtc_packaging/debian_harmattan/copyright \
    qtc_packaging/debian_harmattan/rules \
    qtc_packaging/debian_harmattan/control \
    qtc_packaging/debian_harmattan/compat \
    qtc_packaging/debian_harmattan/changelog \
    qml/RustPubSub/*.qml

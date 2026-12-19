cmake_minimum_required(VERSION 3.22)

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    project(finn-share-ui LANGUAGES CXX)
    set(CMAKE_CXX_STANDARD 20)
    set(CMAKE_CXX_STANDARD_REQUIRED ON)
    find_package(FinnSDK REQUIRED)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 Network Svg WebChannel WebEngineQuick WebEngineWidgets)
find_package(Qt6 QUIET COMPONENTS DBus)
set(CMAKE_AUTOMOC ON)

set(WIRE_PAGES "${CMAKE_CURRENT_SOURCE_DIR}/../../pages")
file(GLOB WIRE_WW "${WIRE_PAGES}/vendor/wireweave/src/*.js")

qt_add_executable(finn-share-ui
    main.cpp
    share_controller.hpp
    share_controller.cpp
    wire_transport.hpp
    wire_transport.cpp
)

set_source_files_properties(qml/ShareWindow.qml PROPERTIES QT_RESOURCE_ALIAS ShareWindow.qml)
set_source_files_properties(qml/HandshakeGesture.qml PROPERTIES QT_RESOURCE_ALIAS HandshakeGesture.qml)
qt_add_qml_module(finn-share-ui
    URI FinnShareUI
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml
    QML_FILES
        qml/ShareWindow.qml
        qml/HandshakeGesture.qml
)

qt_add_resources(finn-share-ui "handshake_media"
    PREFIX "/qt/qml/FinnShareUI"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/qml"
    FILES
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/discover.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/give.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/shake.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/success.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/wave-0.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/wave-1.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/wave-2.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/wave-3.png
        ${CMAKE_CURRENT_SOURCE_DIR}/qml/gestures/wave-4.png
)

qt_add_resources(finn-share-ui "handshake_fonts"
    PREFIX "/handshake/fonts"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/fonts"
    FILES
        ${CMAKE_CURRENT_SOURCE_DIR}/fonts/FixelText-Regular.ttf
        ${CMAKE_CURRENT_SOURCE_DIR}/fonts/FixelText-Medium.ttf
        ${CMAKE_CURRENT_SOURCE_DIR}/fonts/FixelText-SemiBold.ttf
        ${CMAKE_CURRENT_SOURCE_DIR}/fonts/FixelDisplay-Medium.otf
        ${CMAKE_CURRENT_SOURCE_DIR}/fonts/FixelDisplay-SemiBold.otf
        ${CMAKE_CURRENT_SOURCE_DIR}/fonts/OFL.txt
)

qt_add_resources(finn-share-ui "ui_assets"
    PREFIX "/icons"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/icons"
    FILES
        ${CMAKE_CURRENT_SOURCE_DIR}/icons/finnshare.svg
        ${CMAKE_CURRENT_SOURCE_DIR}/icons/handshake.svg
)

qt_add_resources(finn-share-ui "wire_assets"
    PREFIX "/wire"
    BASE "${WIRE_PAGES}"
    FILES
        ${WIRE_PAGES}/native-wire.html
        ${WIRE_PAGES}/native-wire.js
        ${WIRE_PAGES}/wire.js
        ${WIRE_PAGES}/vendor/nostr-tools.js
        ${WIRE_PAGES}/vendor/xstate.js
        ${WIRE_PAGES}/vendor/qrcode-generator.js
        ${WIRE_PAGES}/vendor/wireweave/LICENSE
        ${WIRE_WW}
)

target_link_libraries(finn-share-ui PRIVATE
    FinnSDK::FinnUIQml
    Qt6::WebChannel
    Qt6::WebEngineQuick
    Qt6::WebEngineWidgets
)
if(TARGET Qt6::DBus)
    target_link_libraries(finn-share-ui PRIVATE Qt6::DBus)
    target_compile_definitions(finn-share-ui PRIVATE FINN_HAVE_QTDBUS=1)
endif()

include(GNUInstallDirs)
install(TARGETS finn-share-ui RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}")

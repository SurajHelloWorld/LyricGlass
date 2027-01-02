cmake_minimum_required(VERSION 3.22)
project(LyricGlass VERSION 1.1.2 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
include(GNUInstallDirs)
include(CTest)

set(QT_MAJOR_VERSION 6)
find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Network DBus Qml Quick)
find_package(Qt6 6.4 QUIET COMPONENTS Test ShaderTools)
find_package(ECM QUIET NO_MODULE)
if(ECM_FOUND)
    set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
    include(KDEInstallDirs6 OPTIONAL)
endif()
find_package(KF6Wallet QUIET)
find_package(PkgConfig QUIET)

if(PkgConfig_FOUND)
    pkg_check_modules(TAGLIB QUIET taglib)
endif()

# ── Shared core library (parsers, matcher, classifier, selector, clock, cache) ──
add_library(lyricglass_core STATIC
    src/helper/Matcher.cpp
    src/helper/Parsers.cpp
    src/plugin/MusicClassifier.cpp
    src/plugin/SessionSelector.cpp
    src/plugin/SyncClock.cpp
    src/plugin/ArtworkPalette.cpp
    src/plugin/LyricsCache.cpp
    src/plugin/LocalLyrics.cpp
    src/plugin/WallpaperProvider.cpp
    src/plugin/SecretStore.cpp
)
target_include_directories(lyricglass_core PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src/common
    ${CMAKE_CURRENT_SOURCE_DIR}/src/helper
    ${CMAKE_CURRENT_SOURCE_DIR}/src/plugin
)
target_link_libraries(lyricglass_core PUBLIC Qt6::Core Qt6::Gui)

if(KF6Wallet_FOUND)
    target_compile_definitions(lyricglass_core PUBLIC HAVE_KF6_WALLET)
    target_link_libraries(lyricglass_core PUBLIC KF6::Wallet)
    message(STATUS "LyricGlass: KF6::Wallet enabled")
else()
    message(STATUS "LyricGlass: KF6::Wallet not found; using 0600 owner-only fallback store")
endif()

if(TAGLIB_FOUND)
    target_compile_definitions(lyricglass_core PUBLIC HAVE_TAGLIB)
    target_include_directories(lyricglass_core PUBLIC ${TAGLIB_INCLUDE_DIRS})
    target_link_libraries(lyricglass_core PUBLIC ${TAGLIB_LIBRARIES})
    message(STATUS "LyricGlass: TagLib enabled for embedded local lyrics")
endif()

# ── Isolated network helper executable (lyricglass-helper) ──
add_executable(lyricglass-helper
    src/helper/main.cpp
    src/helper/ProviderEngine.cpp
)
target_include_directories(lyricglass-helper PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src/common
    ${CMAKE_CURRENT_SOURCE_DIR}/src/helper
)
target_link_libraries(lyricglass-helper PRIVATE lyricglass_core Qt6::Network)
install(TARGETS lyricglass-helper DESTINATION ${CMAKE_INSTALL_LIBEXECDIR})

# ── Private QML extension plugin (io.github.surajhelloworld.lyricglass) ──
add_library(lyricglass_plugin MODULE
    src/plugin/LyricGlassPlugin.cpp
    src/plugin/LyricGlassController.cpp
    src/plugin/MprisWatcher.cpp
    src/plugin/HelperClient.cpp
)
target_link_libraries(lyricglass_plugin PRIVATE
    lyricglass_core
    Qt6::DBus
    Qt6::Qml
    Qt6::Quick
)
if(DEFINED KDE_INSTALL_QMLDIR)
    set(QML_PLUGIN_DEST "${KDE_INSTALL_QMLDIR}/io/github/surajhelloworld/lyricglass")
else()
    set(QML_PLUGIN_DEST "${CMAKE_INSTALL_LIBDIR}/qt6/qml/io/github/surajhelloworld/lyricglass")
endif()
install(TARGETS lyricglass_plugin DESTINATION ${QML_PLUGIN_DEST})

file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/qmldir"
    "module io.github.surajhelloworld.lyricglass\nplugin lyricglass_plugin\n"
)
install(FILES "${CMAKE_CURRENT_BINARY_DIR}/qmldir" DESTINATION ${QML_PLUGIN_DEST})

# ── Bake Qt 6 RHI Liquid Glass shaders via qsb ──
find_program(QSB_EXECUTABLE NAMES qsb qsb-qt6 HINTS /usr/lib/qt6/bin /usr/lib64/qt6/bin)
if(DEFINED KDE_INSTALL_DATADIR)
    set(PLASMOID_DEST "${KDE_INSTALL_DATADIR}/plasma/plasmoids/io.github.surajhelloworld.lyricglass")
else()
    set(PLASMOID_DEST "${CMAKE_INSTALL_DATADIR}/plasma/plasmoids/io.github.surajhelloworld.lyricglass")
endif()
if(QSB_EXECUTABLE)
    message(STATUS "LyricGlass: baking Liquid Glass shaders with ${QSB_EXECUTABLE}")
    foreach(SHADER liquidglass.vert liquidglass.frag)
        set(SRC "${CMAKE_CURRENT_SOURCE_DIR}/package/contents/ui/shaders/${SHADER}")
        set(OUT "${CMAKE_CURRENT_BINARY_DIR}/${SHADER}.qsb")
        add_custom_command(
            OUTPUT "${OUT}"
            COMMAND "${QSB_EXECUTABLE}" --glsl "100es,120,150" --hlsl 50 --msl 12 -o "${OUT}" "${SRC}"
            DEPENDS "${SRC}"
            COMMENT "Baking shader ${SHADER}.qsb"
        )
        list(APPEND BAKED_SHADERS "${OUT}")
    endforeach()
    add_custom_target(lyricglass_shaders ALL DEPENDS ${BAKED_SHADERS})
    install(FILES ${BAKED_SHADERS} DESTINATION "${PLASMOID_DEST}/contents/ui/shaders")
else()
    message(WARNING "LyricGlass: qsb tool not found — install qt6-shadertools to bake Liquid Glass shaders")
endif()

# ── Install Plasma 6 widget package ──
install(DIRECTORY package/ DESTINATION "${PLASMOID_DEST}")

# ── Automated Tests (headless-safe across all distro build farms) ──
if(BUILD_TESTING AND Qt6Test_FOUND)
    add_executable(tst_lyricglass
        tests/tst_lyricglass.cpp
        src/helper/ProviderEngine.cpp
        src/plugin/HelperClient.cpp
    )
    target_link_libraries(tst_lyricglass PRIVATE lyricglass_core Qt6::Network Qt6::Test)
    add_dependencies(tst_lyricglass lyricglass-helper)
    add_test(NAME tst_lyricglass COMMAND tst_lyricglass)
    set_tests_properties(tst_lyricglass PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
endif()

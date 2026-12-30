cmake_minimum_required(VERSION 3.21)
project(ms-shortcuts LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(PkgConfig REQUIRED)
pkg_check_modules(DESKTOP REQUIRED IMPORTED_TARGET gio-unix-2.0 xkbcommon)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Test)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB ms_shortcuts_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM ms_shortcuts_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(ms_shortcuts_core STATIC ${ms_shortcuts_sources})
target_include_directories(ms_shortcuts_core PUBLIC src)
target_link_libraries(ms_shortcuts_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus PkgConfig::DESKTOP)
target_compile_options(ms_shortcuts_core PUBLIC -Wall -Wextra)

add_executable(ms-shortcuts src/main.cpp src/resources.qrc)
target_link_libraries(ms-shortcuts PRIVATE ms_shortcuts_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(ms_shortcuts_tests tests/ms_shortcuts_tests.cpp src/resources.qrc)
target_link_libraries(ms_shortcuts_tests PRIVATE ms_shortcuts_core Qt6::Test)
add_test(NAME ms_shortcuts_tests COMMAND ms_shortcuts_tests)
set_tests_properties(ms_shortcuts_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS ms-shortcuts RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/ms-shortcuts.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/ms-shortcuts-256.png RENAME ms-shortcuts.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/256x256/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/ms-shortcuts)

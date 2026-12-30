cmake_minimum_required(VERSION 3.21)
project(atajos LANGUAGES CXX)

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
file(GLOB atajos_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM atajos_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(atajos_core STATIC ${atajos_sources})
target_include_directories(atajos_core PUBLIC src)
target_link_libraries(atajos_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus PkgConfig::DESKTOP)
target_compile_options(atajos_core PUBLIC -Wall -Wextra)

add_executable(atajos src/main.cpp src/resources.qrc)
target_link_libraries(atajos PRIVATE atajos_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(atajos_tests tests/atajos_tests.cpp src/resources.qrc)
target_link_libraries(atajos_tests PRIVATE atajos_core Qt6::Test)
add_test(NAME atajos_tests COMMAND atajos_tests)
set_tests_properties(atajos_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS atajos RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/atajos.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/atajos-256.png RENAME atajos.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/256x256/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/atajos)

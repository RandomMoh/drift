cmake_minimum_required(VERSION 3.21)
project(drift LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Concurrent Qml Quick QuickControls2 DBus Test)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB drift_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM drift_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(drift_core STATIC ${drift_sources})
target_include_directories(drift_core PUBLIC src)
target_link_libraries(drift_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Concurrent Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
target_compile_options(drift_core PUBLIC -Wall -Wextra)

add_executable(drift src/main.cpp src/resources.qrc)
target_link_libraries(drift PRIVATE drift_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(drift_tests tests/drift_tests.cpp src/resources.qrc)
target_link_libraries(drift_tests PRIVATE drift_core Qt6::Test)
# Each case is its own test, so they run side by side and a failure names itself.
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS tests/drift_tests.cpp)
file(STRINGS tests/drift_tests.cpp drift_cases REGEX "^    void [a-zA-Z]+\\(\\) {$")
foreach(line IN LISTS drift_cases)
  string(REGEX REPLACE "^    void ([a-zA-Z]+)\\(\\) {$" "\\1" case "${line}")
  add_test(NAME ${case} COMMAND drift_tests ${case})
  set_tests_properties(${case} PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen TIMEOUT 60)
endforeach()

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS drift RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/drift.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/drift.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES share/drift.portal DESTINATION ${CMAKE_INSTALL_DATADIR}/xdg-desktop-portal/portals)
install(FILES
  share/org.freedesktop.impl.portal.desktop.drift.service
  share/org.freedesktop.FileManager1.service
  DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/drift)

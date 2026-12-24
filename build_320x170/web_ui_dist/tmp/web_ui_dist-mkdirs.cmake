# Distributed under the OSI-approved BSD 3-Clause License.  See accompanying
# file Copyright.txt or https://cmake.org/licensing for details.

cmake_minimum_required(VERSION 3.5)

# If CMAKE_DISABLE_SOURCE_CHANGES is set to true and the source directory is an
# existing directory in our source tree, calling file(MAKE_DIRECTORY) on it
# would cause a fatal error, even though it would be a no-op.
if(NOT EXISTS "C:/mn/nerd-os-rs-2.0.0/main/http_server/axe-os")
  file(MAKE_DIRECTORY "C:/mn/nerd-os-rs-2.0.0/main/http_server/axe-os")
endif()
file(MAKE_DIRECTORY
  "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/src/web_ui_dist-build"
  "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist"
  "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/tmp"
  "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/src/web_ui_dist-stamp"
  "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/src"
  "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/src/web_ui_dist-stamp"
)

set(configSubDirs )
foreach(subDir IN LISTS configSubDirs)
    file(MAKE_DIRECTORY "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/src/web_ui_dist-stamp/${subDir}")
endforeach()
if(cfgdir)
  file(MAKE_DIRECTORY "C:/mn/nerd-os-rs-2.0.0/build_320x170/web_ui_dist/src/web_ui_dist-stamp${cfgdir}") # cfgdir has leading slash
endif()

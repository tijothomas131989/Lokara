cmake_minimum_required(VERSION 3.14)
project(lokara_ui LANGUAGES CXX)

set(BINARY_NAME "lokara_ui")

cmake_policy(SET CMP0063 NEW)

set(CMAKE_INSTALL_RPATH "$ORIGIN/lib")

if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
  include(flutter/ephemeral/generated_config.cmake)
endif()

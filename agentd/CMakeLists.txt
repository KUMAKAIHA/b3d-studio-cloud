cmake_minimum_required(VERSION 3.16)
project(b3d-agentd CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

add_executable(agentd src/agentd.cpp)
target_include_directories(agentd PRIVATE
  ${CMAKE_CURRENT_SOURCE_DIR}/src
  ${CMAKE_CURRENT_SOURCE_DIR}/../third_party
  ${CMAKE_CURRENT_SOURCE_DIR}/../third_party/root)
target_link_libraries(agentd PRIVATE dl pthread)
target_compile_options(agentd PRIVATE -Wall -Wextra -Wno-unused-parameter)

install(TARGETS agentd RUNTIME DESTINATION bin)

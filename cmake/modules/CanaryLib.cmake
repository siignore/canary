# CanaryLib - Populates sources and settings for the core target
# This module adds all source subdirectories to the CORE_TARGET_NAME target

# Add include directories for all sources
target_include_directories(
    ${CORE_TARGET_NAME}
    PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}
)

# Add boost/di include directory if found
if(BOOST_DI_INCLUDE_DIRS)
    target_include_directories(
        ${CORE_TARGET_NAME}
        PRIVATE ${BOOST_DI_INCLUDE_DIRS}
    )
endif()

# Add source directories
add_subdirectory(protobuf)
add_subdirectory(account)
add_subdirectory(config)
add_subdirectory(creatures)
add_subdirectory(database)
add_subdirectory(game)
add_subdirectory(io)
add_subdirectory(items)
add_subdirectory(kv)
add_subdirectory(lib)
add_subdirectory(lua)
add_subdirectory(map)
add_subdirectory(security)
add_subdirectory(server)
add_subdirectory(utils)

target_sources(
    ${CORE_TARGET_NAME}
    PRIVATE canary_server.cpp
)

# Packages not pre-loaded by BaseConfig
find_package(fmt CONFIG REQUIRED)
find_package(spdlog CONFIG REQUIRED)
find_package(pugixml CONFIG REQUIRED)
find_package(CURL CONFIG REQUIRED)
find_package(MbedTLS CONFIG REQUIRED)
find_package(unofficial-argon2 CONFIG REQUIRED)

# Link protobuf and external dependencies to the core target
target_link_libraries(
    ${CORE_TARGET_NAME}
    PUBLIC protobuf
           LuaJIT::LuaJIT
           MySQL::MySQL
           CURL::libcurl
           ZLIB::ZLIB
           fmt::fmt
           pugixml::pugixml
           spdlog::spdlog
           unofficial::argon2::libargon2
           Threads::Threads
    PRIVATE MbedTLS::mbedcrypto
)

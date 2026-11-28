# *****************************************************************************
# Project protobuf
# *****************************************************************************
project(protobuf)

find_package(Threads)

# Locate protoc compiler
set(PROTOC_EXECUTABLE "")

# Check the known vcpkg_installed location (manifest mode)
set(_PROTOC_CANDIDATES
    "${CMAKE_SOURCE_DIR}/vcpkg_installed/x64-windows/tools/protobuf/protoc.exe"
    "${CMAKE_SOURCE_DIR}/vcpkg_installed/x64-windows/tools/protobuf/protoc"
)

foreach(_CANDIDATE ${_PROTOC_CANDIDATES})
    if(EXISTS "${_CANDIDATE}")
        set(PROTOC_EXECUTABLE "${_CANDIDATE}")
        break()
    endif()
endforeach()

# If still not found, try find_program
if(NOT PROTOC_EXECUTABLE)
    find_program(PROTOC_EXECUTABLE NAMES protoc.exe protoc)
endif()

if(PROTOC_EXECUTABLE)
    message(STATUS "Found protoc: ${PROTOC_EXECUTABLE}")
else()
    message(FATAL_ERROR "protoc compiler not found. Please ensure protobuf is installed via vcpkg.")
endif()

# Define proto files
set(PROTOBUF_PROTOS
    appearances.proto
    kv.proto
)

# Set output directory for generated files
set(PROTOBUF_OUT_DIR "${CMAKE_CURRENT_BINARY_DIR}/generated")
file(MAKE_DIRECTORY "${PROTOBUF_OUT_DIR}")

# Generate .pb.cc and .pb.h files from .proto files
set(PROTOBUF_GENERATED_FILES)
foreach(proto_file ${PROTOBUF_PROTOS})
    set(proto_path "${CMAKE_CURRENT_SOURCE_DIR}/${proto_file}")
    get_filename_component(proto_name "${proto_file}" NAME_WE)

    set(proto_cc "${PROTOBUF_OUT_DIR}/${proto_name}.pb.cc")
    set(proto_h "${PROTOBUF_OUT_DIR}/${proto_name}.pb.h")

    # Use forward slashes for all paths (CMake will handle conversion)
    string(REPLACE "\\" "/" proto_out_dir_fwd "${PROTOBUF_OUT_DIR}")

    # Add custom command to generate protobuf files
    # Use relative path from WORKING_DIRECTORY so proto_path matches
    add_custom_command(
        OUTPUT "${proto_cc}" "${proto_h}"
        COMMAND "${PROTOC_EXECUTABLE}"
            --cpp_out="${proto_out_dir_fwd}"
            --proto_path=.
            "${proto_file}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        DEPENDS "${proto_path}"
        COMMENT "Generating ${proto_name}.pb.{cc,h} from ${proto_file}"
    )

    list(APPEND PROTOBUF_GENERATED_FILES "${proto_cc}" "${proto_h}")
endforeach()

# Create a library target for the generated protobuf code
add_library(${PROJECT_NAME}_generated STATIC ${PROTOBUF_GENERATED_FILES})
target_include_directories(
    ${PROJECT_NAME}_generated
    PUBLIC "${PROTOBUF_OUT_DIR}"
)
target_link_libraries(
    ${PROJECT_NAME}_generated
    PUBLIC protobuf::libprotobuf-lite
)

# Create an interface library for protobuf dependencies
add_library(${PROJECT_NAME} INTERFACE)
target_link_libraries(
    ${PROJECT_NAME}
    INTERFACE ${PROJECT_NAME}_generated
)
target_include_directories(
    ${PROJECT_NAME}
    INTERFACE "${PROTOBUF_OUT_DIR}"
)

message(STATUS "Protobuf code generation configured for ${PROTOBUF_PROTOS}")

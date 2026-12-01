# Idempotent patch applier for CMake (used by FetchContent and local builds).
# Required variables: PATCH_FILE or PATCH_FILES (pipe- or semicolon-separated list), WORK_DIR (defaults to CMAKE_CURRENT_SOURCE_DIR)
# Optional variables: CHECK_ONLY (ON to require patch already applied without mutating WORK_DIR)
set(_dc_patches "")
if(DEFINED PATCH_FILES AND NOT "${PATCH_FILES}" STREQUAL "")
    string(REPLACE "|" ";" _dc_patches "${PATCH_FILES}")
elseif(DEFINED PATCH_FILE AND NOT "${PATCH_FILE}" STREQUAL "")
    set(_dc_patches "${PATCH_FILE}")
else()
    message(FATAL_ERROR "apply-patch.cmake: PATCH_FILE or PATCH_FILES must be provided.")
endif()

if(NOT DEFINED WORK_DIR)
    set(WORK_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
endif()

find_program(GIT_EXE git REQUIRED)

foreach(_patch IN LISTS _dc_patches)
    if(NOT EXISTS "${_patch}")
        message(FATAL_ERROR "apply-patch.cmake: patch file not found: ${_patch}")
    endif()

    # If reverse-check succeeds, the patch is already applied — nothing to do.
    execute_process(
        COMMAND "${GIT_EXE}" apply --reverse --check --ignore-whitespace "${_patch}"
        WORKING_DIRECTORY "${WORK_DIR}"
        RESULT_VARIABLE rev_res
        OUTPUT_QUIET ERROR_QUIET
    )
    if(rev_res EQUAL 0)
        message(STATUS "dc-unity: patch already applied (${_patch})")
        continue()
    endif()

    if(CHECK_ONLY)
        message(FATAL_ERROR
            "dc-unity: required patch is not applied to local tree ${WORK_DIR}: ${_patch}\n"
            "Apply it manually, pass -DDC_UNITY_PATCH_LOCAL_SUBMODULE=ON to patch in-place, "
            "or pass -DDC_UNITY_FETCH_LIBDATACHANNEL=ON to build from a fetched copy.")
    endif()

    execute_process(
        COMMAND "${GIT_EXE}" apply --ignore-whitespace "${_patch}"
        WORKING_DIRECTORY "${WORK_DIR}"
        RESULT_VARIABLE apply_res
        OUTPUT_VARIABLE apply_out
        ERROR_VARIABLE apply_err
    )
    if(NOT apply_res EQUAL 0)
        message(FATAL_ERROR "dc-unity: failed to apply patch ${_patch}:\n${apply_out}\n${apply_err}")
    endif()
    message(STATUS "dc-unity: applied patch ${_patch}")
endforeach()

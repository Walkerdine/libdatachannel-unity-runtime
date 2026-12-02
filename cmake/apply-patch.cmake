# Idempotent patch applier for CMake (used by FetchContent and local submodule builds).
# Required variables: PATCH_FILE or PATCH_FILES (pipe- or semicolon-separated list), WORK_DIR (defaults to CMAKE_CURRENT_SOURCE_DIR)
# Optional variables:
#   CHECK_ONLY (ON to require patch already applied without mutating WORK_DIR)
#   EXTRA_WORK_DIR + EXTRA_PATCH_FILES (optional nested submodule directory relative to WORK_DIR and its pipe/semicolon patch list)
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

function(_dc_apply_patches_in_dir _dir _patches_var)
    if(NOT IS_DIRECTORY "${_dir}")
        message(FATAL_ERROR "apply-patch.cmake: working directory not found: ${_dir}")
    endif()
    foreach(_patch IN LISTS ${_patches_var})
        if(NOT EXISTS "${_patch}")
            message(FATAL_ERROR "apply-patch.cmake: patch file not found: ${_patch}")
        endif()

        # If reverse-check succeeds, the patch is already applied — nothing to do.
        execute_process(
            COMMAND "${GIT_EXE}" apply --reverse --check --ignore-whitespace "${_patch}"
            WORKING_DIRECTORY "${_dir}"
            RESULT_VARIABLE rev_res
            OUTPUT_QUIET ERROR_QUIET
        )
        if(rev_res EQUAL 0)
            message(STATUS "dc-unity: patch already applied (${_patch})")
            continue()
        endif()

        if(CHECK_ONLY)
            message(FATAL_ERROR
                "dc-unity: required patch is not applied to local tree ${_dir}: ${_patch}\n"
                "Apply it manually, pass -DDC_UNITY_PATCH_LOCAL_SUBMODULE=ON to patch in-place, "
                "or pass -DDC_UNITY_FETCH_LIBDATACHANNEL=ON to build from a fetched copy.")
        endif()

        execute_process(
            COMMAND "${GIT_EXE}" apply --ignore-whitespace "${_patch}"
            WORKING_DIRECTORY "${_dir}"
            RESULT_VARIABLE apply_res
            OUTPUT_VARIABLE apply_out
            ERROR_VARIABLE apply_err
        )
        if(NOT apply_res EQUAL 0)
            message(FATAL_ERROR "dc-unity: failed to apply patch ${_patch} in ${_dir}:\n${apply_out}\n${apply_err}")
        endif()
        message(STATUS "dc-unity: applied patch ${_patch}")
    endforeach()
endfunction()

_dc_apply_patches_in_dir("${WORK_DIR}" _dc_patches)

if(DEFINED EXTRA_PATCH_FILES AND NOT "${EXTRA_PATCH_FILES}" STREQUAL "")
    if(NOT DEFINED EXTRA_WORK_DIR OR "${EXTRA_WORK_DIR}" STREQUAL "")
        message(FATAL_ERROR "apply-patch.cmake: EXTRA_WORK_DIR must be provided with EXTRA_PATCH_FILES.")
    endif()
    if(IS_ABSOLUTE "${EXTRA_WORK_DIR}")
        set(_extra_dir "${EXTRA_WORK_DIR}")
    else()
        set(_extra_dir "${WORK_DIR}/${EXTRA_WORK_DIR}")
    endif()
    string(REPLACE "|" ";" _dc_extra_patches "${EXTRA_PATCH_FILES}")
    _dc_apply_patches_in_dir("${_extra_dir}" _dc_extra_patches)
endif()

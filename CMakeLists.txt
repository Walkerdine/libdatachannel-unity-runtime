cmake_minimum_required(VERSION 3.21)

set(CMAKE_POLICY_DEFAULT_CMP0077 NEW)
set(CMAKE_POLICY_DEFAULT_CMP0091 NEW)

if(POLICY CMP0077)
    cmake_policy(SET CMP0077 NEW)
endif()
if(POLICY CMP0091)
    cmake_policy(SET CMP0091 NEW)
endif()

project(libdatachannel-unity-runtime
    VERSION 0.25.0
    DESCRIPTION "Self-contained native libdatachannel build for Unity (Windows, UWP, Linux, macOS, iOS, tvOS, visionOS, Android)"
    LANGUAGES C CXX)

option(DC_UNITY_BUILD_STATIC "Build datachannel as a static library (enabled automatically for iOS, tvOS, visionOS)" OFF)
option(DC_UNITY_STATIC_RUNTIME "Statically link C/C++ runtime (MSVC /MT on Windows Desktop, libstdc++/libgcc on Linux)" ON)
option(DC_UNITY_STATIC_OPENSSL "Statically link OpenSSL into the plugin binary" ON)
option(DC_UNITY_USE_MBEDTLS "Use static Mbed TLS 3.6 LTS instead of OpenSSL 3 (Android, Apple embedded, UWP)" OFF)
option(DC_UNITY_ENABLE_MEDIA "Enable WebRTC Media / SRTP / RTP Track support (links static libsrtp2)" ON)
option(DC_UNITY_OPTIMIZE_SIZE "Enable dead-code elimination, ICF, visibility hiding, and reproducible path suppression in Release/MinSizeRel builds" ON)
option(DC_UNITY_ENABLE_LTO "Enable Link-Time Optimization for non-UWP shared library builds (always forced OFF on UWP and Apple static .a)" ON)
option(DC_UNITY_FETCH_LIBDATACHANNEL "Fetch libdatachannel via FetchContent if deps/libdatachannel is absent" OFF)
set(DC_UNITY_LIBDATACHANNEL_TAG "v0.25.0" CACHE STRING "libdatachannel git tag used when fetching")
set(DC_UNITY_LIBDATACHANNEL_DIR "${CMAKE_CURRENT_SOURCE_DIR}/deps/libdatachannel" CACHE PATH "Path to libdatachannel source tree")

set(DC_UNITY_APPLE_EMBEDDED OFF)
if(IOS OR CMAKE_SYSTEM_NAME STREQUAL "tvOS" OR CMAKE_SYSTEM_NAME STREQUAL "visionOS")
    set(DC_UNITY_APPLE_EMBEDDED ON)
    set(DC_UNITY_BUILD_STATIC ON)
    set(CMAKE_C_VISIBILITY_PRESET hidden)
    set(CMAKE_CXX_VISIBILITY_PRESET hidden)
    set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
    # Prevent C tentative COMMON symbols (e.g. usrsctp globals) that ld -r -exported_symbol cannot localize.
    add_compile_options($<$<COMPILE_LANGUAGE:C>:-fno-common>)
endif()

set(DC_UNITY_IS_UWP OFF)
if(CMAKE_SYSTEM_NAME STREQUAL "WindowsStore")
    set(DC_UNITY_IS_UWP ON)
    # UWP / Windows Store DLLs must use the dynamic UWP C runtime (/MD).
    set(DC_UNITY_STATIC_RUNTIME OFF)
endif()

set(CMAKE_POSITION_INDEPENDENT_CODE ON)

if(DC_UNITY_APPLE_EMBEDDED OR DC_UNITY_BUILD_STATIC OR DC_UNITY_IS_UWP)
    # Apple static .a archives must remain free of LTO bitcode for Xcode portability,
    # and UWP COFF .obj files must remain inspectable by dumpbin /symbols for WACK audits.
    set(DC_UNITY_ENABLE_LTO OFF)
endif()

# Configure static runtime before adding subdirectories so usrsctp, libjuice, and libdatachannel inherit it.
if(MSVC AND DC_UNITY_STATIC_RUNTIME)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

# Reproducible path suppression, hidden visibility, and section splitting (Release/MinSizeRel)
# configured before add_subdirectory so libdatachannel, libjuice, usrsctp, and libsrtp2 inherit them.
if(DC_UNITY_OPTIMIZE_SIZE)
    set(_dc_opt_cfg "$<CONFIG:Release,MinSizeRel>")
    if(MSVC)
        # Keep RTTI enabled for libdatachannel (src/description.cpp uses dynamic_cast).
        add_compile_options(
            "$<${_dc_opt_cfg}:/Gy>"
            "$<${_dc_opt_cfg}:/Gw>"
            "$<${_dc_opt_cfg}:/Zc:inline>"
            "$<${_dc_opt_cfg}:/Zf>"
        )
        set(_dc_trim_roots "${CMAKE_SOURCE_DIR}" "${CMAKE_BINARY_DIR}")
        if(EXISTS "${DC_UNITY_LIBDATACHANNEL_DIR}")
            get_filename_component(_dc_sub_abs "${DC_UNITY_LIBDATACHANNEL_DIR}" ABSOLUTE)
            list(APPEND _dc_trim_roots "${_dc_sub_abs}")
        endif()
        list(REMOVE_DUPLICATES _dc_trim_roots)
        foreach(_dc_root IN LISTS _dc_trim_roots)
            file(TO_NATIVE_PATH "${_dc_root}" _dc_root_native)
            file(TO_CMAKE_PATH "${_dc_root}" _dc_root_cmake)
            add_compile_options(
                "$<${_dc_opt_cfg}:/d1trimfile:${_dc_root_native}\\>"
                "$<${_dc_opt_cfg}:/d1trimfile:${_dc_root_cmake}/>"
            )
        endforeach()
    else()
        set(CMAKE_C_VISIBILITY_PRESET hidden)
        set(CMAKE_CXX_VISIBILITY_PRESET hidden)
        set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
        add_compile_options(
            "$<${_dc_opt_cfg}:-ffunction-sections>"
            "$<${_dc_opt_cfg}:-fdata-sections>"
            "$<${_dc_opt_cfg}:-ffile-prefix-map=${CMAKE_SOURCE_DIR}=.>"
            "$<${_dc_opt_cfg}:-ffile-prefix-map=${CMAKE_BINARY_DIR}=.>"
        )
        if(EXISTS "${DC_UNITY_LIBDATACHANNEL_DIR}")
            get_filename_component(_dc_sub_abs "${DC_UNITY_LIBDATACHANNEL_DIR}" ABSOLUTE)
            if(NOT _dc_sub_abs STREQUAL "${CMAKE_SOURCE_DIR}/deps/libdatachannel")
                add_compile_options("$<${_dc_opt_cfg}:-ffile-prefix-map=${_dc_sub_abs}=deps/libdatachannel>")
            endif()
        endif()
    endif()
endif()

if(DC_UNITY_USE_MBEDTLS)
    set(DC_UNITY_STATIC_OPENSSL OFF)
    set(_dc_mbed_cfg_dir "${CMAKE_CURRENT_SOURCE_DIR}/cmake/mbedtls")
    if(DEFINED MBEDTLS_ROOT_DIR AND EXISTS "${MBEDTLS_ROOT_DIR}")
        if(NOT MBEDTLS_INCLUDE_DIR AND EXISTS "${MBEDTLS_ROOT_DIR}/include")
            set(MBEDTLS_INCLUDE_DIR "${MBEDTLS_ROOT_DIR}/include")
        endif()
        if(NOT MBEDTLS_LIBRARY)
            foreach(_cand IN ITEMS
                "${MBEDTLS_ROOT_DIR}/lib/${CMAKE_STATIC_LIBRARY_PREFIX}mbedtls${CMAKE_STATIC_LIBRARY_SUFFIX}"
                "${MBEDTLS_ROOT_DIR}/lib/libmbedtls.a"
                "${MBEDTLS_ROOT_DIR}/lib/mbedtls.lib")
                if(EXISTS "${_cand}")
                    set(MBEDTLS_LIBRARY "${_cand}")
                    break()
                endif()
            endforeach()
        endif()
        if(NOT MBEDX509_LIBRARY)
            foreach(_cand IN ITEMS
                "${MBEDTLS_ROOT_DIR}/lib/${CMAKE_STATIC_LIBRARY_PREFIX}mbedx509${CMAKE_STATIC_LIBRARY_SUFFIX}"
                "${MBEDTLS_ROOT_DIR}/lib/libmbedx509.a"
                "${MBEDTLS_ROOT_DIR}/lib/mbedx509.lib")
                if(EXISTS "${_cand}")
                    set(MBEDX509_LIBRARY "${_cand}")
                    break()
                endif()
            endforeach()
        endif()
        if(NOT MBEDCRYPTO_LIBRARY)
            foreach(_cand IN ITEMS
                "${MBEDTLS_ROOT_DIR}/lib/${CMAKE_STATIC_LIBRARY_PREFIX}mbedcrypto${CMAKE_STATIC_LIBRARY_SUFFIX}"
                "${MBEDTLS_ROOT_DIR}/lib/libmbedcrypto.a"
                "${MBEDTLS_ROOT_DIR}/lib/mbedcrypto.lib")
                if(EXISTS "${_cand}")
                    set(MBEDCRYPTO_LIBRARY "${_cand}")
                    break()
                endif()
            endforeach()
        endif()
    endif()

    if(NOT MBEDTLS_INCLUDE_DIR OR NOT EXISTS "${MBEDTLS_INCLUDE_DIR}/mbedtls/ssl.h")
        message(FATAL_ERROR "DC_UNITY_USE_MBEDTLS=ON but mbedtls/ssl.h was not found. Pass -DMBEDTLS_ROOT_DIR=<prefix> or -DMBEDTLS_INCLUDE_DIR=<dir>.")
    endif()
    foreach(_var IN ITEMS MBEDTLS_LIBRARY MBEDX509_LIBRARY MBEDCRYPTO_LIBRARY)
        if(NOT ${_var} OR NOT EXISTS "${${_var}}")
            message(FATAL_ERROR "DC_UNITY_USE_MBEDTLS=ON but ${_var} was not found ('${${_var}}'). Pass -DMBEDTLS_ROOT_DIR=<prefix> or explicit library paths.")
        endif()
    endforeach()

    # Populate ALL-CAPS cache vars for deps/libsrtp/cmake/FindMbedTLS.cmake AND pre-create
    # MbedTLS::Mbed* imported targets for libdatachannel so neither ever resolves system/Homebrew libs.
    set(MBEDTLS_INCLUDE_DIRS "${MBEDTLS_INCLUDE_DIR};${_dc_mbed_cfg_dir}" CACHE STRING "" FORCE)
    set(MBEDTLS_LIBRARY "${MBEDTLS_LIBRARY}" CACHE FILEPATH "" FORCE)
    set(MBEDX509_LIBRARY "${MBEDX509_LIBRARY}" CACHE FILEPATH "" FORCE)
    set(MBEDCRYPTO_LIBRARY "${MBEDCRYPTO_LIBRARY}" CACHE FILEPATH "" FORCE)
    set(MBEDTFPSACRYPTO_LIBRARY "MBEDTFPSACRYPTO_LIBRARY-NOTFOUND" CACHE FILEPATH "" FORCE)
    set(MBEDTLS_LIBRARIES "${MBEDTLS_LIBRARY};${MBEDX509_LIBRARY};${MBEDCRYPTO_LIBRARY}" CACHE STRING "" FORCE)
    set(MbedTLS_INCLUDE_DIR "${MBEDTLS_INCLUDE_DIR}" CACHE PATH "" FORCE)
    set(MbedTLS_LIBRARY "${MBEDTLS_LIBRARY}" CACHE FILEPATH "" FORCE)
    set(MbedX509_LIBRARY "${MBEDX509_LIBRARY}" CACHE FILEPATH "" FORCE)
    set(MbedCrypto_LIBRARY "${MBEDCRYPTO_LIBRARY}" CACHE FILEPATH "" FORCE)

    if(NOT TARGET MbedTLS::MbedCrypto)
        add_library(MbedTLS::MbedCrypto STATIC IMPORTED)
        set_target_properties(MbedTLS::MbedCrypto PROPERTIES
            IMPORTED_LOCATION "${MBEDCRYPTO_LIBRARY}"
            INTERFACE_INCLUDE_DIRECTORIES "${MBEDTLS_INCLUDE_DIRS}"
            INTERFACE_COMPILE_DEFINITIONS "MBEDTLS_USER_CONFIG_FILE=\"dc_unity_mbedtls_config.h\""
        )
    endif()
    if(NOT TARGET MbedTLS::MbedX509)
        add_library(MbedTLS::MbedX509 STATIC IMPORTED)
        set_target_properties(MbedTLS::MbedX509 PROPERTIES
            IMPORTED_LOCATION "${MBEDX509_LIBRARY}"
            INTERFACE_INCLUDE_DIRECTORIES "${MBEDTLS_INCLUDE_DIRS}"
            INTERFACE_COMPILE_DEFINITIONS "MBEDTLS_USER_CONFIG_FILE=\"dc_unity_mbedtls_config.h\""
            INTERFACE_LINK_LIBRARIES "MbedTLS::MbedCrypto"
        )
    endif()
    if(NOT TARGET MbedTLS::MbedTLS)
        add_library(MbedTLS::MbedTLS STATIC IMPORTED)
        set_target_properties(MbedTLS::MbedTLS PROPERTIES
            IMPORTED_LOCATION "${MBEDTLS_LIBRARY}"
            INTERFACE_INCLUDE_DIRECTORIES "${MBEDTLS_INCLUDE_DIRS}"
            INTERFACE_COMPILE_DEFINITIONS "MBEDTLS_USER_CONFIG_FILE=\"dc_unity_mbedtls_config.h\""
            INTERFACE_LINK_LIBRARIES "MbedTLS::MbedX509;MbedTLS::MbedCrypto"
        )
    endif()
elseif(DC_UNITY_STATIC_OPENSSL)
    set(OPENSSL_USE_STATIC_LIBS ON CACHE BOOL "" FORCE)
    if(MSVC AND DC_UNITY_STATIC_RUNTIME)
        set(OPENSSL_MSVC_STATIC_RT ON CACHE BOOL "" FORCE)
    endif()
    # Pin static OpenSSL paths before add_subdirectory so libsrtp2 (configured before
    # libdatachannel's own Apple OpenSSL block) never resolves Homebrew's shared OpenSSL.
    if(APPLE AND DEFINED OPENSSL_ROOT_DIR AND EXISTS "${OPENSSL_ROOT_DIR}")
        if(EXISTS "${OPENSSL_ROOT_DIR}/include")
            set(OPENSSL_INCLUDE_DIR "${OPENSSL_ROOT_DIR}/include" CACHE PATH "" FORCE)
        endif()
        if(EXISTS "${OPENSSL_ROOT_DIR}/lib/libcrypto.a")
            set(OPENSSL_CRYPTO_LIBRARY "${OPENSSL_ROOT_DIR}/lib/libcrypto.a" CACHE FILEPATH "" FORCE)
        endif()
        if(EXISTS "${OPENSSL_ROOT_DIR}/lib/libssl.a")
            set(OPENSSL_SSL_LIBRARY "${OPENSSL_ROOT_DIR}/lib/libssl.a" CACHE FILEPATH "" FORCE)
        endif()
    endif()
endif()

# Configure libdatachannel: DataChannels + WebSockets + Media/SRTP (configurable),
# all internal submodules (libjuice, usrsctp, libsrtp2, plog) built statically.
if(DC_UNITY_BUILD_STATIC)
    set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
else()
    set(BUILD_SHARED_LIBS ON CACHE BOOL "" FORCE)
endif()
set(BUILD_SHARED_DEPS_LIBS OFF CACHE BOOL "" FORCE)
if(DC_UNITY_ENABLE_MEDIA)
    set(NO_MEDIA OFF CACHE BOOL "" FORCE)
    set(LIBSRTP_TEST_APPS OFF CACHE BOOL "" FORCE)
    set(ENABLE_WARNINGS_AS_ERRORS OFF CACHE BOOL "" FORCE)
    if(DC_UNITY_USE_MBEDTLS)
        set(ENABLE_MBEDTLS ON CACHE BOOL "" FORCE)
        set(ENABLE_OPENSSL OFF CACHE BOOL "" FORCE)
    else()
        set(ENABLE_MBEDTLS OFF CACHE BOOL "" FORCE)
        set(ENABLE_OPENSSL ON CACHE BOOL "" FORCE)
    endif()
else()
    set(NO_MEDIA ON CACHE BOOL "" FORCE)
endif()
set(NO_WEBSOCKET OFF CACHE BOOL "" FORCE)
set(NO_EXAMPLES ON CACHE BOOL "" FORCE)
set(NO_TESTS ON CACHE BOOL "" FORCE)
set(USE_GNUTLS OFF CACHE BOOL "" FORCE)
if(DC_UNITY_USE_MBEDTLS)
    set(USE_MBEDTLS ON CACHE BOOL "" FORCE)
else()
    set(USE_MBEDTLS OFF CACHE BOOL "" FORCE)
endif()
set(USE_NICE OFF CACHE BOOL "" FORCE)
set(PREFER_SYSTEM_LIB OFF CACHE BOOL "" FORCE)
set(CAPI_STDCALL OFF CACHE BOOL "" FORCE)

option(DC_UNITY_PATCH_LOCAL_SUBMODULE "Allow CMake to patch local deps/libdatachannel and deps/libjuice in-place (required patches: system-root-ca.patch, mbedtls-win32-threading.patch, peer-stats-c-api.patch, ice-restart.patch, rtp-packetizer-fixes.patch, channel-peek-fix.patch, sctp-start-deadlock.patch, opaque-message-noexcept.patch, libjuice-mux-restart.patch)" OFF)

set(_dc_required_patches "")
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/system-root-ca.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/system-root-ca.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/mbedtls-win32-threading.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/mbedtls-win32-threading.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/peer-stats-c-api.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/peer-stats-c-api.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/ice-restart.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/ice-restart.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/rtp-packetizer-fixes.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/rtp-packetizer-fixes.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/channel-peek-fix.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/channel-peek-fix.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/sctp-start-deadlock.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/sctp-start-deadlock.patch")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/opaque-message-noexcept.patch")
    list(APPEND _dc_required_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/opaque-message-noexcept.patch")
endif()
string(JOIN "|" _dc_required_patches_joined ${_dc_required_patches})

set(_dc_libjuice_patches "")
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/patches/libjuice-mux-restart.patch")
    list(APPEND _dc_libjuice_patches "${CMAKE_CURRENT_SOURCE_DIR}/patches/libjuice-mux-restart.patch")
endif()
string(JOIN "|" _dc_libjuice_patches_joined ${_dc_libjuice_patches})

if(NOT DC_UNITY_FETCH_LIBDATACHANNEL AND EXISTS "${DC_UNITY_LIBDATACHANNEL_DIR}/CMakeLists.txt")
    message(STATUS "dc-unity: using local libdatachannel at ${DC_UNITY_LIBDATACHANNEL_DIR}")
    set(_dc_patch_check_only ON)
    if(DC_UNITY_PATCH_LOCAL_SUBMODULE)
        set(_dc_patch_check_only OFF)
    endif()

    if(_dc_required_patches)
        execute_process(
            COMMAND "${CMAKE_COMMAND}"
                "-DPATCH_FILES=${_dc_required_patches_joined}"
                "-DWORK_DIR=${DC_UNITY_LIBDATACHANNEL_DIR}"
                "-DCHECK_ONLY=${_dc_patch_check_only}"
                -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/apply-patch.cmake"
            RESULT_VARIABLE dc_patch_res
        )
        if(NOT dc_patch_res EQUAL 0)
            message(FATAL_ERROR
                "dc-unity: required patches (system-root-ca.patch, mbedtls-win32-threading.patch, peer-stats-c-api.patch, ice-restart.patch, rtp-packetizer-fixes.patch, channel-peek-fix.patch, sctp-start-deadlock.patch, opaque-message-noexcept.patch) are not applied to ${DC_UNITY_LIBDATACHANNEL_DIR}. "
                "Apply them manually, pass -DDC_UNITY_PATCH_LOCAL_SUBMODULE=ON, or pass -DDC_UNITY_FETCH_LIBDATACHANNEL=ON.")
        endif()
    endif()

    if(_dc_libjuice_patches)
        set(_dc_libjuice_dir "${DC_UNITY_LIBDATACHANNEL_DIR}/deps/libjuice")
        if(NOT EXISTS "${_dc_libjuice_dir}/src/conn_mux.c")
            message(FATAL_ERROR
                "dc-unity: expected nested submodule libjuice at ${_dc_libjuice_dir} to apply libjuice-mux-restart.patch. "
                "Run 'git submodule update --init --recursive' or pass -DDC_UNITY_FETCH_LIBDATACHANNEL=ON.")
        endif()
        execute_process(
            COMMAND "${CMAKE_COMMAND}"
                "-DPATCH_FILES=${_dc_libjuice_patches_joined}"
                "-DWORK_DIR=${_dc_libjuice_dir}"
                "-DCHECK_ONLY=${_dc_patch_check_only}"
                -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/apply-patch.cmake"
            RESULT_VARIABLE dc_juice_patch_res
        )
        if(NOT dc_juice_patch_res EQUAL 0)
            message(FATAL_ERROR
                "dc-unity: required libjuice patch (libjuice-mux-restart.patch) is not applied to ${_dc_libjuice_dir}. "
                "Apply it manually, pass -DDC_UNITY_PATCH_LOCAL_SUBMODULE=ON, or pass -DDC_UNITY_FETCH_LIBDATACHANNEL=ON.")
        endif()
    endif()

    add_subdirectory("${DC_UNITY_LIBDATACHANNEL_DIR}" "${CMAKE_BINARY_DIR}/libdatachannel" EXCLUDE_FROM_ALL)
else()
    include(FetchContent)
    message(STATUS "dc-unity: fetching libdatachannel ${DC_UNITY_LIBDATACHANNEL_TAG}")
    set(DC_UNITY_FETCH_PATCH_ARGS "")
    if(_dc_required_patches)
        set(_dc_fetch_extra_args "")
        if(_dc_libjuice_patches)
            set(_dc_fetch_extra_args
                "-DEXTRA_WORK_DIR=deps/libjuice"
                "-DEXTRA_PATCH_FILES=${_dc_libjuice_patches_joined}")
        endif()
        set(DC_UNITY_FETCH_PATCH_ARGS
            PATCH_COMMAND "${CMAKE_COMMAND}"
                "-DPATCH_FILES=${_dc_required_patches_joined}"
                ${_dc_fetch_extra_args}
                -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/apply-patch.cmake")
    endif()
    FetchContent_Declare(
        libdatachannel
        GIT_REPOSITORY https://github.com/paullouisageneau/libdatachannel.git
        GIT_TAG "${DC_UNITY_LIBDATACHANNEL_TAG}"
        GIT_SHALLOW TRUE
        GIT_SUBMODULES_RECURSE TRUE
        ${DC_UNITY_FETCH_PATCH_ARGS}
    )
    FetchContent_MakeAvailable(libdatachannel)
endif()

# Ensure the datachannel target is built as part of the default ALL target.
add_custom_target(dc-unity-plugin ALL DEPENDS datachannel)

if(DC_UNITY_USE_MBEDTLS AND TARGET srtp2)
    # libsrtp2 links raw ${MBEDTLS_LIBRARIES} paths rather than MbedTLS::MbedTLS, so propagate
    # MBEDTLS_USER_CONFIG_FILE explicitly to guarantee identical struct layouts across all TUs.
    target_compile_definitions(srtp2 PRIVATE MBEDTLS_USER_CONFIG_FILE="dc_unity_mbedtls_config.h")
    target_include_directories(srtp2 PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/cmake/mbedtls")
endif()

if(DC_UNITY_OPTIMIZE_SIZE)
    set(_dc_opt_cfg "$<CONFIG:Release,MinSizeRel>")
    if(NOT WIN32 AND NOT DC_UNITY_APPLE_EMBEDDED AND TARGET datachannel)
        # libdatachannel's rtc.h defines RTC_C_EXPORT empty on non-Windows; keep src/capi.cpp
        # default-visible so linker version-script / -exported_symbol exports rtc* while all
        # internal C++ translation units remain hidden.
        get_target_property(_dc_sources datachannel SOURCES)
        foreach(_dc_src IN LISTS _dc_sources)
            if(_dc_src MATCHES "(^|/)capi\\.cpp$")
                set_source_files_properties("${_dc_src}"
                    TARGET_DIRECTORY datachannel
                    PROPERTIES COMPILE_OPTIONS "-fvisibility=default"
                )
            endif()
        endforeach()
    endif()

    # Preserve full -O2/-O3 (/O2) throughput on hot packet/media paths (srtp2, usrsctp) and on
    # Desktop/Server OpenSSL targets; apply -Oz/-Os strictly to Mbed TLS client control-plane TUs.
    if(DC_UNITY_USE_MBEDTLS AND NOT MSVC)
        if(CMAKE_CXX_COMPILER_ID MATCHES "Clang")
            set(_dc_client_size_flag "-Oz")
        else()
            set(_dc_client_size_flag "-Os")
        endif()
        foreach(_dc_size_tgt IN ITEMS datachannel juice juice-static)
            if(TARGET ${_dc_size_tgt})
                target_compile_options(${_dc_size_tgt} PRIVATE
                    "$<${_dc_opt_cfg}:${_dc_client_size_flag}>"
                )
            endif()
        endforeach()
    endif()

    # Strip unwind tables strictly on pure-C static dependencies (Linux/Android ELF only;
    # never on C++ datachannel which catches exceptions).
    if(UNIX AND NOT APPLE)
        foreach(_dc_c_dep IN ITEMS juice juice-static usrsctp srtp2)
            if(TARGET ${_dc_c_dep})
                target_compile_options(${_dc_c_dep} PRIVATE
                    "$<${_dc_opt_cfg}:-fno-unwind-tables>"
                    "$<${_dc_opt_cfg}:-fno-asynchronous-unwind-tables>"
                )
            endif()
        endforeach()
    endif()

    if(MSVC AND NOT DC_UNITY_BUILD_STATIC)
        target_link_options(datachannel PRIVATE
            "$<${_dc_opt_cfg}:/OPT:REF>"
            "$<${_dc_opt_cfg}:/OPT:ICF=5>"
            "$<${_dc_opt_cfg}:/INCREMENTAL:NO>"
            "$<${_dc_opt_cfg}:/BREPRO>"
            "$<${_dc_opt_cfg}:/DEBUG:NONE>"
        )
    endif()
endif()

if(DC_UNITY_ENABLE_LTO AND NOT DC_UNITY_BUILD_STATIC AND NOT DC_UNITY_APPLE_EMBEDDED AND NOT DC_UNITY_IS_UWP)
    include(CheckIPOSupported)
    check_ipo_supported(RESULT _dc_ipo_supported OUTPUT _dc_ipo_error LANGUAGES C CXX)
    if(_dc_ipo_supported)
        message(STATUS "dc-unity: enabling Release/MinSizeRel LTO on datachannel shared build")
        foreach(_dc_lto_tgt IN ITEMS datachannel juice juice-static usrsctp srtp2)
            if(TARGET ${_dc_lto_tgt})
                set_target_properties(${_dc_lto_tgt} PROPERTIES
                    INTERPROCEDURAL_OPTIMIZATION_RELEASE ON
                    INTERPROCEDURAL_OPTIMIZATION_MINSIZEREL ON
                )
            endif()
        endforeach()
    else()
        message(WARNING "dc-unity: LTO requested but unsupported by toolchain: ${_dc_ipo_error}")
    endif()
endif()

set_target_properties(datachannel PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/artifacts"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/artifacts"
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/artifacts"
)

foreach(cfg IN ITEMS DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
    string(TOUPPER "${cfg}" cfg_upper)
    set_target_properties(datachannel PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY_${cfg_upper} "${CMAKE_BINARY_DIR}/artifacts"
        LIBRARY_OUTPUT_DIRECTORY_${cfg_upper} "${CMAKE_BINARY_DIR}/artifacts"
        ARCHIVE_OUTPUT_DIRECTORY_${cfg_upper} "${CMAKE_BINARY_DIR}/artifacts"
    )
endforeach()

if(DC_UNITY_IS_UWP)
    # UWP links WindowsApp.lib automatically (providing WACK-approved Cert* TLS chain validation
    # and BCrypt APIs); do NOT link desktop-only Crypt32/User32/Advapi32/BCrypt import libraries.
    # Visual Studio UWP (.vcxproj) enables /sdl by default, promoting C4703 in upstream usrsctp to a hard error.
    if(TARGET usrsctp)
        target_compile_options(usrsctp PRIVATE /wd4703)
    endif()
elseif(WIN32)
    if(DC_UNITY_USE_MBEDTLS)
        # Static Mbed TLS 3.6 and Windows CryptoAPI TLS chain verification on Desktop need Crypt32 and BCrypt.
        target_link_libraries(datachannel PRIVATE crypt32 bcrypt)
    else()
        # Static OpenSSL 3 and Windows CryptoAPI TLS chain verification on Desktop need Crypt32 and BCrypt in addition to ws2_32.
        target_link_libraries(datachannel PRIVATE crypt32 bcrypt advapi32 user32)
    endif()
elseif(DC_UNITY_APPLE_EMBEDDED)
    # Static archive for Unity iOS / tvOS / visionOS ([DllImport("__Internal")]);
    # CI merges libdatachannel.a + libjuice + libusrsctp + libsrtp2 (when enabled) + TLS libs via ld -r + libtool.
    # Link Security and CoreFoundation for native SecTrust OS Root CA verification on wss://.
    set_property(TARGET datachannel PROPERTY VERSION)
    set_property(TARGET datachannel PROPERTY SOVERSION)
    target_link_libraries(datachannel PRIVATE
        "-framework Security"
        "-framework CoreFoundation"
    )
elseif(APPLE)
    # macOS Universal 2 dylib with @loader_path install name and rtc*-only symbol visibility.
    set_property(TARGET datachannel PROPERTY VERSION)
    set_property(TARGET datachannel PROPERTY SOVERSION)
    set_target_properties(datachannel PROPERTIES
        INSTALL_NAME_DIR "@loader_path"
        BUILD_WITH_INSTALL_NAME_DIR ON
    )
    if(DC_UNITY_USE_MBEDTLS)
        target_link_libraries(datachannel PRIVATE
            "-framework Security"
            "-framework CoreFoundation"
        )
    endif()
    if(NOT DC_UNITY_BUILD_STATIC)
        target_link_options(datachannel PRIVATE
            -Wl,-exported_symbol,_rtc*
        )
        if(DC_UNITY_OPTIMIZE_SIZE)
            target_link_options(datachannel PRIVATE
                "$<$<CONFIG:Release,MinSizeRel>:-Wl,-dead_strip>"
            )
        endif()
    endif()
elseif(ANDROID)
    # Android shared plugin: c++_static STL, 16 KB page alignment (Android 15+ Google Play),
    # and rtc*-only symbol visibility via version script.
    set_property(TARGET datachannel PROPERTY VERSION)
    set_property(TARGET datachannel PROPERTY SOVERSION)
    set_target_properties(datachannel PROPERTIES
        NO_SONAME OFF
    )
    target_link_libraries(datachannel PRIVATE ${CMAKE_DL_LIBS} log)
    if(NOT DC_UNITY_BUILD_STATIC)
        target_link_options(datachannel PRIVATE
            -Wl,--exclude-libs,ALL
            -Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/cmake/datachannel.map
            -Wl,-z,noexecstack
            -Wl,-z,max-page-size=16384
        )
        if(DC_UNITY_OPTIMIZE_SIZE)
            target_link_options(datachannel PRIVATE
                "$<$<CONFIG:Release,MinSizeRel>:-Wl,--gc-sections>"
                "$<$<CONFIG:Release,MinSizeRel>:-Wl,--icf=safe>"
                "$<$<CONFIG:Release,MinSizeRel>:-Wl,--pack-dyn-relocs=android>"
            )
        endif()
    endif()
elseif(UNIX)
    # Linux x64/arm64 shared plugin: unversioned libdatachannel.so, static libstdc++/libgcc,
    # and rtc*-only symbol visibility so static OpenSSL/Mbed TLS never collides with UnityPlayer.
    set_property(TARGET datachannel PROPERTY VERSION)
    set_property(TARGET datachannel PROPERTY SOVERSION)
    set_target_properties(datachannel PROPERTIES
        NO_SONAME OFF
    )
    if(DC_UNITY_STATIC_OPENSSL)
        target_link_libraries(datachannel PRIVATE ${CMAKE_DL_LIBS})
    endif()
    if(DC_UNITY_STATIC_RUNTIME)
        target_link_options(datachannel PRIVATE -static-libstdc++ -static-libgcc)
    endif()
    if(NOT DC_UNITY_BUILD_STATIC)
        target_link_options(datachannel PRIVATE
            -Wl,--exclude-libs,ALL
            -Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/cmake/datachannel.map
            -Wl,-z,noexecstack
        )
        if(DC_UNITY_OPTIMIZE_SIZE)
            target_link_options(datachannel PRIVATE
                "$<$<CONFIG:Release,MinSizeRel>:-Wl,--gc-sections>"
            )
            if(CMAKE_CXX_COMPILER_ID STREQUAL "Clang")
                find_program(_dc_lld NAMES ld.lld lld)
                if(_dc_lld)
                    target_link_options(datachannel PRIVATE
                        "$<$<CONFIG:Release,MinSizeRel>:-fuse-ld=lld>"
                        "$<$<CONFIG:Release,MinSizeRel>:-Wl,--icf=safe>"
                    )
                endif()
            endif()
        endif()
    endif()
endif()

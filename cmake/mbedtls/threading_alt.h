/*
 * Alternate Mbed TLS mutex definition for Windows Desktop / UWP (SRWLOCK).
 *
 * Uses opaque pointer storage matching Win32/UWP SRWLOCK (struct _RTL_SRWLOCK { void *Ptr; })
 * to avoid pulling <windows.h> (and its winsock.h / X509_NAME macro collisions) into every
 * translation unit that includes <mbedtls/threading.h>. Exact size, alignment, and offset
 * invariants are static_assert-verified in libdatachannel src/impl/tls.cpp.
 */
#ifndef DC_UNITY_MBEDTLS_THREADING_ALT_H
#define DC_UNITY_MBEDTLS_THREADING_ALT_H

#ifdef _WIN32
typedef struct mbedtls_threading_mutex_t {
    void *lock;
    int is_valid;
} mbedtls_threading_mutex_t;
#endif

#endif /* DC_UNITY_MBEDTLS_THREADING_ALT_H */

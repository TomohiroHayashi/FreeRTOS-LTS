#ifndef CORE_PKCS11_CONFIG_H
#define CORE_PKCS11_CONFIG_H

#include "FreeRTOS.h"

#define pkcs11configPKCS11_MALLOC             pvPortMalloc
#define pkcs11configPKCS11_FREE               vPortFree
#define pkcs11configPKCS11_DEFAULT_USER_PIN   "0000"
#define pkcs11configMAX_LABEL_LENGTH          32
#define pkcs11configMAX_NUM_OBJECTS           6
#define pkcs11configMAX_SESSIONS              10
#define pkcs11configPAL_DESTROY_SUPPORTED     0
#define pkcs11configOTA_SUPPORTED             0
#define pkcs11configJITP_CODEVERIFY_ROOT_CERT_SUPPORTED 0

#endif

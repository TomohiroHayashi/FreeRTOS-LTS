#ifndef FREERTOS_IP_CONFIG_H
#define FREERTOS_IP_CONFIG_H

#define ipconfigBYTE_ORDER                  pdFREERTOS_LITTLE_ENDIAN
#define ipconfigIPv4_BACKWARD_COMPATIBLE    0
#define ipconfigUSE_DHCP                    1
#define ipconfigUSE_TCP                     1
#define ipconfigUSE_DNS                     1
#define ipconfigNUM_NETWORK_BUFFER_DESCRIPTORS 20
#define ipconfigEVENT_QUEUE_LENGTH          ( ipconfigNUM_NETWORK_BUFFER_DESCRIPTORS + 5 )
#define ipconfigIP_TASK_PRIORITY            ( configMAX_PRIORITIES - 2 )
#define ipconfigIP_TASK_STACK_SIZE_WORDS    ( configMINIMAL_STACK_SIZE * 5 )

#endif

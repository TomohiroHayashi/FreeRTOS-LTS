#include "FreeRTOS.h"
#include "task.h"
#include "core_mqtt.h"
#include "core_json.h"
#include "backoff_algorithm.h"

static void vTask( void * p )
{
    MQTTContext_t ctx;
    ( void ) p;
    ( void ) MQTT_Init( &ctx, NULL, NULL, NULL, NULL );
    ( void ) JSON_Validate( "{}", 2 );
    for( ;; ) { vTaskDelay( 100 ); }
}
int main( void )
{
    xTaskCreate( vTask, "t", configMINIMAL_STACK_SIZE, NULL, 1, NULL );
    vTaskStartScheduler();
    return 0;
}

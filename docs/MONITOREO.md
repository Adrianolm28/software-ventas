# Monitoreo del Sistema de Ventas SyC

## Herramientas
- Spring Boot Actuator: salud y métricas de la aplicación.
- Micrometer: instrumentación y exposición de métricas.
- Prometheus: recolección periódica de métricas.
- Logs JSON Logstash: registros estructurados.

## Direcciones
- Salud: http://localhost:8080/actuator/health
- Métricas: http://localhost:8080/actuator/metrics
- Prometheus: http://localhost:8080/actuator/prometheus
- Consola Prometheus: http://localhost:9090

## Métricas a revisar
- http.server.requests: cantidad, estado y duración de peticiones.
- jvm.memory.used: memoria JVM utilizada.
- jvm.threads.live: hilos activos.
- process.cpu.usage: uso de CPU del proceso.
- system.cpu.usage: uso de CPU del sistema.
- jdbc.connections.active: conexiones activas, si el pool las expone.

## Frecuencia y responsabilidades
Prometheus consulta el backend cada 15 segundos.
Revisar diariamente:
- Disponibilidad y estado de salud.
- Errores HTTP 4xx y 5xx.
- Tiempo de respuesta de los endpoints de ventas.
- Memoria, CPU e hilos de la JVM.
- Errores de conexión a MySQL.

## Umbrales operativos propuestos
- Tiempo de respuesta objetivo: menos de 2 segundos.
- Revisar si los errores HTTP 5xx superan el 5% durante cinco minutos.
- Investigar si la memoria JVM supera el 80% de forma sostenida.
- Investigar indisponibilidad de la base de datos.

Estos umbrales son objetivos de seguimiento, no resultados medidos.

## Registros
Los registros se escriben en logs/ventas.log y en consola.
Se utilizan niveles INFO, WARN y ERROR según la gravedad.
No registrar contraseñas, tokens ni información sensible.

## Seguridad
Solo health y prometheus se exponen públicamente en la configuración de Actuator.
Los demás endpoints requieren rol ADMIN o ADMINISTRADOR.
En producción, proteger también el acceso de red a Prometheus.

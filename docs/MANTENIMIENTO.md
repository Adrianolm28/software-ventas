# Mantenimiento del Sistema de Ventas SyC

## Respaldo de base de datos

Script: scripts/backup-mysql.ps1

Se utiliza mysqldump para generar copias completas de bd_ventas,
incluyendo rutinas, triggers y eventos.

Los archivos se guardan en /backups y se genera un manifiesto JSON
con fecha, tamaño y huella SHA-256.

La contraseña se obtiene de application.yaml y se escribe
temporalmente en un archivo protegido, eliminado al terminar.

## Automatización

Programador de tareas de Windows:

- SyC-Backup-MySQL-Diario: todos los días a las 02:00.
- SyC-Mantenimiento-Semanal: domingos a las 03:00.

Las tareas se ejecutan con el usuario que las registra.
Se utiliza StartWhenAvailable para recuperar ejecuciones omitidas.

## Retención

- Copias de base de datos: 14 días.
- Logs archivados: 30 días.
- Los logs activos no se eliminan.

## Verificación

Ejecutar:

powershell -ExecutionPolicy Bypass -File scripts/backup-mysql.ps1

Comprobar que se genere un archivo .sql y su correspondiente .sql.json.
Verificar la integridad con SHA-256.

## Restauración

La restauración debe probarse primero en una base de datos separada,
nunca sobrescribiendo producción durante una prueba.

1. Crear una base de datos de prueba.
2. Restaurar el archivo SQL con el cliente mysql.
3. Verificar tablas, registros y relaciones.
4. Documentar fecha, archivo y resultado de la prueba.

## Consideración operativa

El equipo debe estar encendido y el usuario debe haber iniciado sesión
para que las tareas con inicio de sesión interactivo se ejecuten.
En producción se recomienda utilizar un gestor de secretos en vez
de mantener credenciales en un YAML.

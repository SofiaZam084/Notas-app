# notas_app_v2

Aplicación de notas desarrollada con Flutter, Node.js y MySQL.

## Descripción

App móvil y web para crear, editar y eliminar notas personales.
Incluye autenticación con JWT, modo offline con sincronización automática
y persistencia local mediante SQLite (móvil) y SharedPreferences (web).

## Requisitos previos

- [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.6 o superior
- [Node.js](https://nodejs.org) 18 o superior
- [XAMPP](https://www.apachefriends.org/) u otro servidor MySQL activo

## Cómo ejecutar el proyecto

### 1. Base de datos
Importa el archivo `notas_db.sql` en phpMyAdmin como base de datos `notas_db`.

### 2. Backend
```bash
cd backend-notas
npm install
npm start
```

## Tecnologías utilizadas

- **Flutter / Dart** — interfaz móvil y web
- **Node.js + Express** — API REST
- **MySQL** — base de datos en servidor
- **SQLite / SharedPreferences** — persistencia local offline
- **JWT** — autenticación

## Recursos de Flutter

- [Documentación oficial](https://docs.flutter.dev/)
- [Cookbook: ejemplos útiles](https://docs.flutter.dev/cookbook)

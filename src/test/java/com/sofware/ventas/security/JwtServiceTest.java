package com.sofware.ventas.security;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Field;

import static org.junit.jupiter.api.Assertions.*;

class JwtServiceTest {

    private JwtService jwtService;

    @BeforeEach
    void configurarServicio() throws Exception {
        jwtService = new JwtService();

        Field secret = JwtService.class.getDeclaredField("secret");
        secret.setAccessible(true);
        secret.set(jwtService, "0123456789abcdef0123456789abcdef");

        Field expiration = JwtService.class.getDeclaredField("expirationMs");
        expiration.setAccessible(true);
        expiration.set(jwtService, 60000L);
    }

    @Test
    void debeGenerarTokenValidoYExtraerUsuario() {
        String token = jwtService.generarToken("usuario-prueba", "ADMIN");

        assertTrue(jwtService.esValido(token));
        assertEquals("usuario-prueba", jwtService.extraerUsername(token));
    }

    @Test
    void debeRechazarTokenMalformado() {
        assertFalse(jwtService.esValido("token-invalido"));
    }
}
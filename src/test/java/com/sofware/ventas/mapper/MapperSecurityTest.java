package com.sofware.ventas.mapper;

import com.sofware.ventas.dto.UsuarioDto;
import com.sofware.ventas.entity.Usuario;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertNull;

class MapperSecurityTest {

    @Test
    void nuncaDebeExponerLaContrasenaAlConvertirUsuario() {
        Usuario usuario = new Usuario();
        usuario.setUsername("usuario-prueba");
        usuario.setPassword("$2a$12$hash-de-prueba");
        usuario.setRol("ADMIN");

        UsuarioDto resultado = new Mapper().toDto(usuario);

        assertNull(resultado.getPassword());
    }
}
/* CASO 1: BONIFICACION DE TRABAJADORES*/ -- METELE MAS CONTEXTO, FALTA EL OBJETIVO FALTA DOCUMENTAR Y PROBAR

--PASO A: SINONIMOS PRIVADOS
CREATE OR REPLACE SYNONYM syn_trab FOR TRABAJADOR;
CREATE OR REPLACE SYNONYM syn_bono_ant FOR BONO_ANTIGUEDAD;
CREATE OR REPLACE SYNONYM syn_tickets FOR TICKETS_CONCIERTO;
-------------------------------------------------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------------------------------------------------

--PASO B: REALIZAMOS LA INSERSION DE DATOS
INSERT INTO detalle_bonificaciones_trabajador(num,rut,nombre_trabajador,sueldo_base,num_ticket,direccion,sistema_salud,monto,bonif_x_ticket,simulacion_x_ticket,simulacion_antiguedad)
SELECT
    -- se cuencia del siguiente valor
    SEQ_DET_BONIF.NEXTVAL,
    TO_CHAR(t.numrut, '99G999G999')|| '-'|| t.dvrut,
    INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno),
    LPAD('$' || TO_CHAR(t.sueldo_base, 'FM999G999G999'),15),
    --numero de ticket manejando nulos
    NVL(TO_CHAR(tc.nro_ticket), 'No hay info'),
    t.direccion,
    --nombre isapre desde la tabla ISAPRE con su alias correspondiente
    i.nombre_isapre,
    --monto ticket, si es nulo es 0
    LPAD('$' || TO_CHAR(NVL(tc.monto_ticket, 0), 'FM999G999G999'), 15),
    --bonificacion + ticket, logica de tramos de 5 y 7%
    LPAD('$' || TO_CHAR(
        CASE
            WHEN tc.monto_ticket > 100000 THEN ROUND(tc.monto_ticket * 0.07)
            WHEN tc.monto_ticket > 5000 THEN ROUND(tc.monto_ticket * 0.05)
            ELSE 0
        END, 'FM999G999G999'
    ),15),
    --simulacion de ticket, sueldo + bono ticket
    LPAD('$' || TO_CHAR(
        t.sueldo_base + 
        CASE
            WHEN tc.monto_ticket > 100000 THEN ROUND(tc.monto_ticket * 0.07)
            WHEN tc.monto_ticket > 5000 THEN ROUND(tc.monto_ticket * 0.07)
            ELSE 0
        END, 'FM999G999G999'
    ),15),
    --Simulacion de antiguedad
    LPAD('$' || TO_CHAR(
        ROUND(t.sueldo_base * (1 + ba.porcentaje)), 'FM999G999G999'
    ),15)
FROM
   --utilizamos el sinonimo de la tabla correspodiente (TRABAJADOR)
   syn_trab t
    -- El JOIN que asegura que no se dupliquen filas por Isapre
    JOIN ISAPRE i ON t.cod_isapre = i.cod_isapre
    -- El JOIN de rango para la antiguedad, se une por rango de años, no por codigo fijo
    JOIN syn_bono_ant ba 
      ON ROUND(MONTHS_BETWEEN(SYSDATE, t.fecing)/12) BETWEEN ba.limite_inferior AND ba.limite_superior
    -- El LEFT JOIN para los que no vendieron tickets
    LEFT JOIN syn_tickets tc ON t.numrut = tc.numrut_t
WHERE
    i.porc_descto_isapre > 4
    AND (MONTHS_BETWEEN(SYSDATE, NVL(t.fecnac, SYSDATE))/12) < 50;
COMMIT;

/*SE REALIZA UNA CONVERSION EXPLICITA EN ORDER BY YA QUE LA COLUMNA MONTO ES DE TIPO VARCHAR2(texto) Y CONTIENE CARACTERES NO NUMERICOS
Con el order by coun, se ordenaria por orden alfabetico*/
SELECT * FROM DETALLE_BONIFICACIONES_TRABAJADOR
ORDER BY 
    TO_NUMBER(REPLACE(REPLACE(monto, '$', ''), '.', '')) DESC, 
    nombre_trabajador ASC;
----------------------------------------------------------------------------------------------------
----------------------------------------------------------------------------------------------------
/*CASO 2: VISTAS
OBJETIVO: GENERAR UNA VISTA DE LECTURA CON LA SIMULACION DE AUMENTOS
PARA CAJEROS CON 1 O 2 CARGAS FAMILIARES
*/

--1. CREAMOS LOS SINONIMOS A NUESTRA PREFERENCIA DE LAS TABLAS QUE NECESITAMOS
-- COMO NECESTIAMOS LA TABLA TRABAJADOR, SE UTILIZARA EL SINONIMO CREADO EN LA CONSULTA ANTERIOR 'syn_trab'
CREATE OR REPLACE SYNONYM sys_bono_esc FOR BONO_ESCOLAR;
CREATE OR REPLACE SYNONYM sys_asig_fam FOR ASIGNACION_FAMILIAR;
-------------------------------------------------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------------------------------------------------

--2. CREAMOS LAS VISTAS
CREATE OR REPLACE VIEW V_AUMENTOS_ESTUDIOS AS
SELECT
    --RUT CON FORMATO
    TO_CHAR(t.numrut, '99G999G999') || '-' || t.dvrut AS "RUT_TRABAJADOR",
    --NOMBRE COMPLETO CONCATENADO Y ALIAS
    INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno) AS "TRABAJADOR",
    --DESCRIPCION DE ESTUDIOS
    UPPER(be.descrip) AS "DESCRIP",
    --PORCENTAJE CON CEROS A LA IZQUIERDA
    TO_CHAR(be.porc_bono, '000000') AS "PCT_ESTUDIOS",
    --SUELDO ACTUAL SIN FORMATO, SOLO NUMEROS
    t.sueldo_base AS "SUELDO_ACTUAL",
    ROUND(t.sueldo_base * (be.porc_bono / 100)) AS "AUMENTO",
    -- SUELDO MAS EL AUMENTO POR BONO ESCOLAR
    LPAD('$' || TO_CHAR(
        t.sueldo_base + ROUND(t.sueldo_base * (be.porc_bono / 100)),
        'FM999G999G999'    
    ),15) AS "SUELDO_AUMENTADO"
FROM 
    syn_trab t
    JOIN sys_bono_esc be ON t.id_escolaridad_t = be.id_escolar
    JOIN TIPO_TRABAJADOR tt ON t.id_categoria_t = tt.id_categoria
WHERE
    --FILTRO 1 SOLO CAJEROS
    UPPER(tt.desc_categoria) = 'CAJERO'
    OR
    --FILTRO 2 SUBCONSULTA, CARGAS FAMILIARES
    (
        SELECT COUNT (*)
        FROM sys_asig_fam af
        WHERE af.numrut_t = t.numrut
    ) BETWEEN 1 AND 2
ORDER BY
    be.porc_bono ASC,
    t.nombre ASC;
--EN el documento, la imagen referencial esta ordenada por rut y por bono de estudio,
-- en la tarea, pide ordenar por bono de estudio y por NOMBRE, por eso no da el mismo resultado.
SELECT * FROM v_aumentos_estudios;

-------------------------------------------------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------------------------------------------------

/*ETAPA 2: OPTIMIZACION DE CONSULTAS*/

--1.- Indice B-TREE NORMAL

CREATE INDEX IDX_TRABAJADOR_APM ON TRABAJADOR(apmaterno);

SELECT * FROM TRABAJADOR WHERE apmaterno = 'CASTILLO';

-----------------------------------------------------------------------
-----------------------------------------------------------------------

--2.- Indice basado en funcion, optimizamos la consulta con UPPER

CREATE INDEX IDX_TRABAJADOR_APM_UPPER ON TRABAJADOR(UPPER(apmaterno));

SELECT * FROM TRABAJADOR WHERE UPPER(apmaterno) = 'CASTILLO';





























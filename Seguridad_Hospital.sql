DROP ROLE IF EXISTS admin_hospital;
DROP ROLE IF EXISTS medico;
DROP ROLE IF EXISTS enfermera;
DROP ROLE IF EXISTS recepcionista;
DROP ROLE IF EXISTS paciente;


CREATE ROLE admin_hospital WITH
    LOGIN
    PASSWORD 'Admin2024!Seguro'
    SUPERUSER
    CREATEDB
    CREATEROLE
    INHERIT
    REPLICATION
    CONNECTION LIMIT -1;

COMMENT ON ROLE admin_hospital IS 'Administrador del sistema hospitalario con acceso completo';

GRANT ALL PRIVILEGES ON SCHEMA hospital TO admin_hospital;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA hospital TO admin_hospital;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA hospital TO admin_hospital;
GRANT ALL PRIVILEGES ON ALL FUNCTIONS IN SCHEMA hospital TO admin_hospital;

ALTER DEFAULT PRIVILEGES IN SCHEMA hospital 
GRANT ALL ON TABLES TO admin_hospital;
ALTER DEFAULT PRIVILEGES IN SCHEMA hospital 
GRANT ALL ON SEQUENCES TO admin_hospital;

CREATE ROLE medico WITH
    LOGIN
    PASSWORD 'Medico2024!Seguro'
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    INHERIT
    CONNECTION LIMIT 10;

COMMENT ON ROLE medico IS 'Médicos del hospital - Acceso a sus pacientes y consultas';

GRANT USAGE ON SCHEMA hospital TO medico;
GRANT SELECT ON departamentos, habitaciones, medicamentos, empleados TO medico;

GRANT SELECT ON pacientes TO medico;

GRANT SELECT, INSERT, UPDATE ON consultas TO medico;
GRANT USAGE, SELECT ON SEQUENCE consultas_id_consulta_seq TO medico;

GRANT SELECT, INSERT, UPDATE ON prescripciones TO medico;
GRANT USAGE, SELECT ON SEQUENCE prescripciones_id_prescripcion_seq TO medico;

GRANT SELECT, INSERT, UPDATE ON hospitalizaciones TO medico;
GRANT USAGE, SELECT ON SEQUENCE hospitalizaciones_id_hospitalizacion_seq TO medico;

GRANT SELECT ON Vista_Medico TO medico;

GRANT EXECUTE ON FUNCTION sp_admision_emergencia TO medico;

CREATE ROLE enfermera WITH
    LOGIN
    PASSWORD 'Enfermera2024!Seguro'
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    INHERIT
    CONNECTION LIMIT 15;

COMMENT ON ROLE enfermera IS 'Personal de enfermería - Gestión de hospitalizaciones';

GRANT USAGE ON SCHEMA hospital TO enfermera;
GRANT SELECT ON departamentos, habitaciones, medicamentos, medicos TO enfermera;

GRANT SELECT ON pacientes TO enfermera;

GRANT SELECT, UPDATE(diagnostico, observaciones) ON hospitalizaciones TO enfermera;

GRANT SELECT ON consultas TO enfermera;

GRANT SELECT ON prescripciones TO enfermera;

CREATE OR REPLACE VIEW Vista_Enfermeria AS
SELECT 
    h.id_hospitalizacion,
    p.nombre || ' ' || p.apellidos AS paciente,
    p.tipo_sangre,
    p.alergias,
    hab.numero AS habitacion,
    hab.tipo AS tipo_habitacion,
    m.nombre || ' ' || m.apellidos AS medico_responsable,
    h.fecha_ingreso,
    h.motivo,
    h.diagnostico,
    h.estado,
    (SELECT STRING_AGG(med.nombre || ' - ' || pr.dosis || ' ' || pr.frecuencia, E'\n')
     FROM prescripciones pr
     INNER JOIN consultas c ON pr.id_consulta = c.id_consulta
     INNER JOIN medicamentos med ON pr.id_medicamento = med.id_medicamento
     WHERE c.id_paciente = p.id_paciente
     AND c.fecha_hora >= h.fecha_ingreso) AS medicamentos_actuales
FROM hospitalizaciones h
INNER JOIN pacientes p ON h.id_paciente = p.id_paciente
INNER JOIN habitaciones hab ON h.id_habitacion = hab.id_habitacion
INNER JOIN medicos m ON h.id_medico = m.id_medico
WHERE h.estado = 'ACTIVA'
ORDER BY hab.numero;

GRANT SELECT ON Vista_Enfermeria TO enfermera;


CREATE ROLE recepcionista WITH
    LOGIN
    PASSWORD 'Recepcion2024!Seguro'
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    INHERIT
    CONNECTION LIMIT 10;

COMMENT ON ROLE recepcionista IS 'Personal de recepción - Gestión de citas y pacientes';

GRANT USAGE ON SCHEMA hospital TO recepcionista;
GRANT SELECT ON departamentos, medicos, habitaciones TO recepcionista;

GRANT SELECT, INSERT, UPDATE(nombre, apellidos, telefono, email, direccion) ON pacientes TO recepcionista;
GRANT USAGE, SELECT ON SEQUENCE pacientes_id_paciente_seq TO recepcionista;

GRANT SELECT, INSERT, UPDATE(estado, fecha_hora) ON consultas TO recepcionista;
GRANT USAGE, SELECT ON SEQUENCE consultas_id_consulta_seq TO recepcionista;

CREATE OR REPLACE VIEW Vista_Disponibilidad_Medicos AS
SELECT 
    m.id_medico,
    m.nombre || ' ' || m.apellidos AS medico,
    m.especialidad,
    d.nombre AS departamento,
    m.estado,
    COUNT(c.id_consulta) FILTER (WHERE DATE(c.fecha_hora) = CURRENT_DATE) AS consultas_hoy,
    COUNT(c.id_consulta) FILTER (WHERE c.fecha_hora > NOW() AND c.estado = 'PROGRAMADA') AS consultas_pendientes
FROM medicos m
INNER JOIN departamentos d ON m.id_departamento = d.id_departamento
LEFT JOIN consultas c ON m.id_medico = c.id_medico
WHERE m.estado = 'ACTIVO'
GROUP BY m.id_medico, m.nombre, m.apellidos, m.especialidad, d.nombre, m.estado
ORDER BY d.nombre, m.nombre;

GRANT SELECT ON Vista_Disponibilidad_Medicos TO recepcionista;

CREATE ROLE paciente WITH
    LOGIN
    PASSWORD 'Paciente2024!Seguro'
    NOSUPERUSER
    NOCREATEDB
    NOCREATEROLE
    INHERIT
    CONNECTION LIMIT 50;

COMMENT ON ROLE paciente IS 'Pacientes del hospital - Acceso solo a su información';

GRANT USAGE ON SCHEMA hospital TO paciente;

GRANT SELECT ON pacientes TO paciente;
GRANT SELECT ON consultas TO paciente;
GRANT SELECT ON prescripciones TO paciente;
GRANT SELECT ON hospitalizaciones TO paciente;
GRANT SELECT ON medicamentos TO paciente;
GRANT SELECT ON medicos TO paciente;
GRANT SELECT ON departamentos TO paciente;

GRANT SELECT ON Vista_Paciente TO paciente;
ALTER TABLE pacientes ENABLE ROW LEVEL SECURITY;

CREATE POLICY policy_admin_pacientes ON pacientes
    FOR ALL
    TO admin_hospital
    USING (true)
    WITH CHECK (true);

CREATE POLICY policy_medico_pacientes ON pacientes
    FOR SELECT
    TO medico
    USING (
        id_paciente IN (
            SELECT DISTINCT c.id_paciente
            FROM consultas c
            INNER JOIN medicos m ON c.id_medico = m.id_medico
            WHERE m.dni = current_user
        )
        OR
        id_paciente IN (
            SELECT DISTINCT h.id_paciente
            FROM hospitalizaciones h
            INNER JOIN medicos m ON h.id_medico = m.id_medico
            WHERE m.dni = current_user
        )
    );

CREATE POLICY policy_paciente_self ON pacientes
    FOR SELECT
    TO paciente
    USING (dni = current_user);

CREATE POLICY policy_recepcionista_pacientes ON pacientes
    FOR SELECT
    TO recepcionista
    USING (true);

CREATE POLICY policy_enfermera_pacientes ON pacientes
    FOR SELECT
    TO enfermera
    USING (
        id_paciente IN (
            SELECT id_paciente FROM hospitalizaciones WHERE estado = 'ACTIVA'
        )
    );

ALTER TABLE consultas ENABLE ROW LEVEL SECURITY;

CREATE POLICY policy_admin_consultas ON consultas
    FOR ALL
    TO admin_hospital
    USING (true)
    WITH CHECK (true);

CREATE POLICY policy_medico_consultas ON consultas
    FOR ALL
    TO medico
    USING (
        id_medico IN (
            SELECT id_medico FROM medicos WHERE dni = current_user
        )
    )
    WITH CHECK (
        id_medico IN (
            SELECT id_medico FROM medicos WHERE dni = current_user
        )
    );

CREATE POLICY policy_paciente_consultas ON consultas
    FOR SELECT
    TO paciente
    USING (
        id_paciente IN (
            SELECT id_paciente FROM pacientes WHERE dni = current_user
        )
    );

CREATE POLICY policy_recepcionista_consultas ON consultas
    FOR ALL
    TO recepcionista
    USING (true)
    WITH CHECK (true);

ALTER TABLE hospitalizaciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY policy_admin_hospitalizaciones ON hospitalizaciones
    FOR ALL TO admin_hospital USING (true) WITH CHECK (true);

CREATE POLICY policy_medico_hospitalizaciones ON hospitalizaciones
    FOR ALL TO medico
    USING (id_medico IN (SELECT id_medico FROM medicos WHERE dni = current_user))
    WITH CHECK (id_medico IN (SELECT id_medico FROM medicos WHERE dni = current_user));

CREATE POLICY policy_enfermera_hospitalizaciones ON hospitalizaciones
    FOR SELECT TO enfermera
    USING (estado = 'ACTIVA');

CREATE POLICY policy_paciente_hospitalizaciones ON hospitalizaciones
    FOR SELECT TO paciente
    USING (id_paciente IN (SELECT id_paciente FROM pacientes WHERE dni = current_user));

ALTER TABLE prescripciones ENABLE ROW LEVEL SECURITY;

CREATE POLICY policy_admin_prescripciones ON prescripciones
    FOR ALL TO admin_hospital USING (true) WITH CHECK (true);

CREATE POLICY policy_medico_prescripciones ON prescripciones
    FOR ALL TO medico
    USING (
        id_consulta IN (
            SELECT id_consulta FROM consultas c
            INNER JOIN medicos m ON c.id_medico = m.id_medico
            WHERE m.dni = current_user
        )
    )
    WITH CHECK (
        id_consulta IN (
            SELECT id_consulta FROM consultas c
            INNER JOIN medicos m ON c.id_medico = m.id_medico
            WHERE m.dni = current_user
        )
    );

CREATE POLICY policy_paciente_prescripciones ON prescripciones
    FOR SELECT TO paciente
    USING (
        id_consulta IN (
            SELECT c.id_consulta FROM consultas c
            INNER JOIN pacientes p ON c.id_paciente = p.id_paciente
            WHERE p.dni = current_user
        )
    );

CREATE INDEX idx_paciente_nombre_completo ON pacientes(nombre, apellidos);

CREATE INDEX idx_paciente_tipo_sangre ON pacientes(tipo_sangre) WHERE tipo_sangre IS NOT NULL;

CREATE INDEX idx_paciente_con_alergias ON pacientes(id_paciente) WHERE alergias IS NOT NULL;

CREATE INDEX idx_paciente_fecha_nac ON pacientes(fecha_nacimiento);

CREATE INDEX idx_consulta_medico_fecha_estado ON consultas(id_medico, fecha_hora DESC, estado);

CREATE INDEX idx_consulta_paciente_fecha_estado ON consultas(id_paciente, fecha_hora DESC, estado);

CREATE INDEX idx_consultas_programadas ON consultas(fecha_hora, id_medico) 
WHERE estado = 'PROGRAMADA';

CREATE INDEX idx_consultas_hoy ON consultas(id_medico, fecha_hora)
WHERE DATE(fecha_hora) = CURRENT_DATE;

CREATE INDEX idx_consulta_estado_fecha ON consultas(estado, fecha_hora DESC);

CREATE INDEX idx_consulta_diagnostico_gin ON consultas USING GIN (to_tsvector('spanish', diagnostico))
WHERE diagnostico IS NOT NULL;

CREATE INDEX idx_hosp_habitacion_activa ON hospitalizaciones(id_habitacion, estado)
WHERE estado = 'ACTIVA';

CREATE INDEX idx_hosp_medico_estado ON hospitalizaciones(id_medico, estado, fecha_ingreso DESC);

CREATE INDEX idx_hosp_paciente_fecha ON hospitalizaciones(id_paciente, fecha_ingreso DESC);

CREATE INDEX idx_hosp_duracion ON hospitalizaciones(fecha_ingreso, fecha_alta)
WHERE fecha_alta IS NOT NULL;

CREATE INDEX idx_habitacion_disponibilidad ON habitaciones(id_departamento, tipo, estado);

CREATE INDEX idx_habitacion_disponible ON habitaciones(id_departamento, tipo, id_habitacion)
WHERE estado = 'DISPONIBLE';

CREATE INDEX idx_habitacion_mantenimiento ON habitaciones(id_habitacion)
WHERE estado = 'MANTENIMIENTO';

CREATE INDEX idx_prescripcion_medicamento_fecha ON prescripciones(id_medicamento, id_consulta);

CREATE INDEX idx_medicamento_nombre_lower ON medicamentos(LOWER(nombre));

CREATE INDEX idx_medicamento_stock_bajo ON medicamentos(id_medicamento, stock)
WHERE stock < 100;

CREATE INDEX idx_medicamento_vencimiento ON medicamentos(fecha_vencimiento)
WHERE fecha_vencimiento IS NOT NULL AND fecha_vencimiento < CURRENT_DATE + INTERVAL '90 days';

CREATE INDEX idx_audit_tabla_operacion_fecha ON audit_log(tabla_afectada, operacion, fecha_hora DESC);

CREATE INDEX idx_audit_tabla_id_registro ON audit_log(tabla_afectada, id_registro, fecha_hora DESC);

CREATE INDEX idx_audit_datos_nuevos_gin ON audit_log USING GIN (datos_nuevos jsonb_path_ops);
CREATE INDEX idx_audit_datos_anteriores_gin ON audit_log USING GIN (datos_anteriores jsonb_path_ops);

CREATE INDEX idx_audit_usuario_fecha ON audit_log(usuario, fecha_hora DESC);


EXPLAIN ANALYZE
SELECT 
    c.id_consulta,
    p.nombre || ' ' || p.apellidos AS paciente,
    c.fecha_hora,
    c.motivo,
    c.estado
FROM consultas c
INNER JOIN pacientes p ON c.id_paciente = p.id_paciente
WHERE c.id_medico = 1
AND c.fecha_hora >= CURRENT_DATE - INTERVAL '30 days'
ORDER BY c.fecha_hora DESC;


EXPLAIN ANALYZE
SELECT 
    h.id_habitacion,
    h.numero,
    h.tipo,
    d.nombre AS departamento
FROM habitaciones h
INNER JOIN departamentos d ON h.id_departamento = d.id_departamento
WHERE h.estado = 'DISPONIBLE'
AND h.id_departamento = 1
AND h.tipo = 'UCI'
ORDER BY h.numero
FOR UPDATE SKIP LOCKED;


EXPLAIN ANALYZE
SELECT 
    med.nombre,
    COUNT(*) AS total_prescripciones,
    RANK() OVER (ORDER BY COUNT(*) DESC) AS ranking
FROM prescripciones pr
INNER JOIN medicamentos med ON pr.id_medicamento = med.id_medicamento
GROUP BY med.id_medicamento, med.nombre
ORDER BY total_prescripciones DESC
LIMIT 20;

EXPLAIN ANALYZE
SELECT 
    c.fecha_hora,
    m.nombre || ' ' || m.apellidos AS medico,
    c.diagnostico,
    COUNT(pr.id_prescripcion) AS num_prescripciones
FROM consultas c
INNER JOIN medicos m ON c.id_medico = m.id_medico
LEFT JOIN prescripciones pr ON c.id_consulta = pr.id_consulta
WHERE c.id_paciente = 1
GROUP BY c.id_consulta, c.fecha_hora, m.nombre, m.apellidos, c.diagnostico
ORDER BY c.fecha_hora DESC;

EXPLAIN ANALYZE
SELECT 
    d.nombre AS departamento,
    COUNT(*) AS total_habitaciones,
    COUNT(*) FILTER (WHERE h.estado = 'DISPONIBLE') AS disponibles,
    COUNT(*) FILTER (WHERE h.estado = 'OCUPADA') AS ocupadas,
    ROUND(AVG(CASE WHEN h.estado = 'OCUPADA' THEN 100 ELSE 0 END), 2) AS tasa_ocupacion
FROM departamentos d
INNER JOIN habitaciones h ON d.id_departamento = h.id_departamento
GROUP BY d.id_departamento, d.nombre
ORDER BY d.nombre;

ANALYZE pacientes;
ANALYZE medicos;
ANALYZE consultas;
ANALYZE hospitalizaciones;
ANALYZE habitaciones;
ANALYZE prescripciones;
ANALYZE medicamentos;
ANALYZE audit_log;

SELECT 
    schemaname,
    tablename,
    indexname,
    idx_scan AS index_scans,
    idx_tup_read AS tuples_read,
    idx_tup_fetch AS tuples_fetched
FROM pg_stat_user_indexes
WHERE schemaname = 'hospital'
ORDER BY idx_scan DESC;

SELECT 
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS total_size,
    pg_size_pretty(pg_relation_size(schemaname||'.'||tablename)) AS table_size,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename) - pg_relation_size(schemaname||'.'||tablename)) AS indexes_size
FROM pg_tables
WHERE schemaname = 'hospital'
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;

ALTER ROLE medico SET statement_timeout = '30min';
ALTER ROLE enfermera SET statement_timeout = '30min';
ALTER ROLE recepcionista SET statement_timeout = '1hour';
ALTER ROLE paciente SET statement_timeout = '15min';

ALTER ROLE medico SET search_path = hospital, public;
ALTER ROLE enfermera SET search_path = hospital, public;
ALTER ROLE recepcionista SET search_path = hospital, public;
ALTER ROLE paciente SET search_path = hospital, public;

CREATE OR REPLACE FUNCTION fn_metricas_rendimiento()
RETURNS TABLE (
    metrica VARCHAR,
    valor TEXT
) LANGUAGE plpgsql AS $$
BEGIN
    RETURN QUERY
    SELECT 'Total Pacientes'::VARCHAR, COUNT(*)::TEXT FROM pacientes
    UNION ALL
    SELECT 'Total Consultas', COUNT(*)::TEXT FROM consultas
    UNION ALL
    SELECT 'Consultas Hoy', COUNT(*)::TEXT FROM consultas WHERE DATE(fecha_hora) = CURRENT_DATE
    UNION ALL
    SELECT 'Habitaciones Disponibles', COUNT(*)::TEXT FROM habitaciones WHERE estado = 'DISPONIBLE'
    UNION ALL
    SELECT 'Hospitalizaciones Activas', COUNT(*)::TEXT FROM hospitalizaciones WHERE estado = 'ACTIVA'
    UNION ALL
    SELECT 'Tamaño BD', pg_size_pretty(pg_database_size(current_database()))
    UNION ALL
    SELECT 'Conexiones Activas', COUNT(*)::TEXT FROM pg_stat_activity WHERE datname = current_database();
END;
$$;


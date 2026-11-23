import { afterAll, beforeAll, describe, expect, it } from 'vitest'
import { randomBytes } from 'node:crypto'
import { Client, Pool } from 'pg'
import { renameDemoDisplayNames } from '../../scripts/demo-names'

const preview = process.env.DATABASE_URL
if (!preview || new URL(preview).pathname !== '/pediatrico_design_000000000000_test') throw new Error('Stable preview connection required; test creates its own disposable database')
const database = `pediatrico_design_${randomBytes(6).toString('hex')}_test`
const adminUrl = new URL(preview)
adminUrl.pathname = '/postgres'
const testUrl = new URL(preview)
testUrl.pathname = `/${database}`
const admin = new Client({ connectionString: adminUrl.href })
const pool = new Pool({ connectionString: testUrl.href })
const childIds = ['child-1', 'child-2']
const userIds = ['doctor-1', 'assistant-1', 'guardian-1', 'guardian-2']
const appointmentIds = ['appointment-1', 'appointment-2']
const bookingIds = ['booking-1', 'booking-2', 'booking-3']

async function rows(table: string, columns: string) {
  return (await pool.query(`SELECT ${columns} FROM ${table} ORDER BY id`)).rows
}

describe('demo display-name upgrade', () => {
  beforeAll(async () => {
    await admin.connect()
    await admin.query(`CREATE DATABASE ${database}`)
    await pool.query('CREATE TABLE patient (id text PRIMARY KEY, name text NOT NULL)')
    await pool.query('CREATE TABLE "user" (id text PRIMARY KEY, name text NOT NULL)')
    await pool.query('CREATE TABLE appointment (id text PRIMARY KEY, patient_id text, name text, contact text)')
    await pool.query('CREATE TABLE booking_request (id text PRIMARY KEY, child_name text, guardian_name text, email text)')
    await pool.query('CREATE TABLE clinic_settings (id text PRIMARY KEY, name text, updated_by text)')
    await pool.query('CREATE TABLE guardian_grant (patient_id text PRIMARY KEY, guardian_id text, relationship text)')
    await pool.query('CREATE TABLE clinical_visit (id text PRIMARY KEY, patient_id text, author_id text)')
    await pool.query('CREATE TABLE visit_result (id text PRIMARY KEY, visit_id text, calculated_by text)')
    await pool.query(`INSERT INTO patient VALUES ('child-1', 'Nube de Papel Uno'), ('child-2', 'Cometa de Cartón Dos'), ('unrelated', 'Paciente ajeno')`)
    await pool.query(`INSERT INTO "user" VALUES ('doctor-1', 'Doctora de Demostración'), ('assistant-1', 'Asistente de Demostración'), ('guardian-1', 'Familia Ficticia Uno'), ('guardian-2', 'Familia Ficticia Dos'), ('other', 'Otro usuario')`)
    await pool.query(`INSERT INTO appointment VALUES ('appointment-1', 'child-1', 'Nube de Papel Uno', 'Contacto ficticio'), ('appointment-2', 'child-2', 'Cometa de Cartón Dos', 'Contacto ficticio'), ('custom', 'child-1', 'Otra cita', 'Otra persona')`)
    await pool.query(`INSERT INTO booking_request VALUES ('booking-1', 'Solicitud Ficticia 1', 'Contacto Ficticio', 'solicitud1@example.invalid'), ('booking-2', 'Solicitud Ficticia 2', 'Contacto Ficticio', 'solicitud2@example.invalid'), ('booking-3', 'Solicitud Ficticia 3', 'Contacto Ficticio', 'solicitud3@example.invalid')`)
    await pool.query(`INSERT INTO clinic_settings VALUES ('clinic', 'Clínica de Demostración Ficticia', 'doctor-1')`)
    await pool.query(`INSERT INTO guardian_grant VALUES ('child-1', 'guardian-1', 'Representante ficticio'), ('child-2', 'guardian-1', 'Representante ficticio')`)
    await pool.query(`INSERT INTO patient VALUES ('f32790f7-1312-4118-9ba2-2ba0d89168be', 'Paciente Demo A'), ('c7701da1-d84e-4c50-a0e4-76b241321596', 'Paciente Demo B')`)
    await pool.query(`INSERT INTO "user" VALUES ('b77862a5-d555-446c-853f-ce2a18715721', 'Doctor Demo')`)
    await pool.query(`INSERT INTO appointment VALUES ('51e742c6-ad73-4d12-96e0-c78920802410', 'f32790f7-1312-4118-9ba2-2ba0d89168be', 'Paciente Demo A', 'doctor.demo@example.invalid')`)
    await pool.query(`INSERT INTO booking_request VALUES ('81e742c6-ad73-4d12-96e0-c78920802410', 'Paciente Demo C', 'Representante Demo', 'representante.demo@example.invalid')`)
    await pool.query(`INSERT INTO clinical_visit VALUES ('visit-1', 'f32790f7-1312-4118-9ba2-2ba0d89168be', 'b77862a5-d555-446c-853f-ce2a18715721')`)
    await pool.query(`INSERT INTO visit_result VALUES ('result-1', 'visit-1', 'b77862a5-d555-446c-853f-ce2a18715721')`)
  })

  afterAll(async () => {
    await pool.end()
    await admin.query(`DROP DATABASE ${database} WITH (FORCE)`)
    await admin.end()
  })

  it('renames only known demo records and keeps family names consistent across appointments and requests', async () => {
    await renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)
    expect((await rows('patient', 'id, name')).find(row => row.id === 'child-1')?.name).toBe('Ana Sofía Moreno Ruiz')
    expect((await rows('patient', 'id, name')).find(row => row.id === 'child-2')?.name).toBe('Mateo Moreno Ruiz')
    expect((await rows('patient', 'id, name')).find(row => row.id === 'unrelated')?.name).toBe('Paciente ajeno')
    expect((await rows('appointment', 'id, name, contact')).find(row => row.id === 'appointment-1')).toMatchObject({ name: 'Ana Sofía Moreno Ruiz', contact: 'familiar@example.invalid' })
    expect((await rows('appointment', 'id, name, contact')).find(row => row.id === 'appointment-2')).toMatchObject({ name: 'Mateo Moreno Ruiz', contact: 'familiar@example.invalid' })
    expect((await rows('appointment', 'id, name, contact')).find(row => row.id === 'custom')).toMatchObject({ name: 'Otra cita', contact: 'Otra persona' })
    expect((await rows('booking_request', 'id, child_name, guardian_name, email')).filter(row => row.id.startsWith('booking-')).map(row => [row.child_name, row.guardian_name, row.email])).toEqual([
      ['Lucía Cárdenas', 'Paula Cárdenas', 'solicitud1@example.invalid'],
      ['Thiago Ponce', 'José Ponce', 'solicitud2@example.invalid'],
      ['Sara Viteri', 'Gabriela Viteri', 'solicitud3@example.invalid']
    ])
    expect((await rows('"user"', 'id, name')).filter(row => row.id !== 'b77862a5-d555-446c-853f-ce2a18715721').map(row => row.name)).toEqual(['Adelita Paredes', 'Andrea Salazar', 'María Fernanda Ruiz', 'Daniela Vera', 'Otro usuario'])
    expect(await rows('clinic_settings', 'id, name')).toEqual([{ id: 'clinic', name: 'Clínica Infantil del Río · Demo' }])
    expect((await pool.query('SELECT relationship FROM guardian_grant ORDER BY patient_id')).rows.map(row => row.relationship)).toEqual(['Representante ficticio', 'Representante ficticio'])
    await renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)
    expect((await rows('patient', 'id, name')).find(row => row.id === 'f32790f7-1312-4118-9ba2-2ba0d89168be')?.name).toBe('Isabella Torres')
    expect((await rows('"user"', 'id, name')).find(row => row.id === 'b77862a5-d555-446c-853f-ce2a18715721')?.name).toBe('Carolina Torres')
    expect((await rows('appointment', 'id, name, contact')).find(row => row.id === '51e742c6-ad73-4d12-96e0-c78920802410')?.name).toBe('Isabella Torres')
    expect((await rows('booking_request', 'id, child_name, guardian_name, email')).find(row => row.id === '81e742c6-ad73-4d12-96e0-c78920802410')?.child_name).toBe('Julián Andrade')
    expect((await pool.query('SELECT count(*)::int AS n FROM clinical_visit')).rows[0].n).toBe(1)
    expect((await pool.query('SELECT count(*)::int AS n FROM visit_result')).rows[0].n).toBe(1)
    await renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)
    expect((await rows('patient', 'id, name')).find(row => row.id === 'child-1')?.name).toBe('Ana Sofía Moreno Ruiz')
  })

  it('leaves a clinic configured by someone else untouched', async () => {
    await pool.query(`UPDATE clinic_settings SET name = 'Mi clínica', updated_by = 'other' WHERE id = 'clinic'`)
    await renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)
    expect(await rows('clinic_settings', 'id, name')).toEqual([{ id: 'clinic', name: 'Mi clínica' }])
  })

  it('refuses edited demo names and rolls back earlier changes', async () => {
    await pool.query(`UPDATE booking_request SET guardian_name = 'Nombre editado' WHERE id = 'booking-3'`)
    await pool.query(`UPDATE patient SET name = 'Nube de Papel Uno' WHERE id = 'child-1'`)
    await expect(renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)).rejects.toThrow(/modified demo/i)
    expect((await rows('patient', 'id, name')).find(row => row.id === 'child-1')?.name).toBe('Nube de Papel Uno')
  })

  it('refuses a modified demo clinic setting without clobbering it', async () => {
    await pool.query(`UPDATE booking_request SET guardian_name = 'Gabriela Viteri' WHERE id = 'booking-3'`)
    await pool.query(`UPDATE clinic_settings SET name = 'Nombre editado', updated_by = 'doctor-1' WHERE id = 'clinic'`)
    await expect(renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)).rejects.toThrow(/modified demo/i)
    expect(await rows('clinic_settings', 'id, name')).toEqual([{ id: 'clinic', name: 'Nombre editado' }])
  })
})

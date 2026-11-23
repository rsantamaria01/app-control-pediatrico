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
    await pool.query(`INSERT INTO patient VALUES ('child-1', 'Nube de Papel Uno'), ('child-2', 'Cometa de Cartón Dos'), ('unrelated', 'Paciente ajeno')`)
    await pool.query(`INSERT INTO "user" VALUES ('doctor-1', 'Doctora de Demostración'), ('assistant-1', 'Asistente de Demostración'), ('guardian-1', 'Familia Ficticia Uno'), ('guardian-2', 'Familia Ficticia Dos'), ('other', 'Otro usuario')`)
    await pool.query(`INSERT INTO appointment VALUES ('appointment-1', 'child-1', 'Nube de Papel Uno', 'Contacto ficticio'), ('appointment-2', 'child-2', 'Cometa de Cartón Dos', 'Contacto ficticio'), ('custom', 'child-1', 'Otra cita', 'Otra persona')`)
    await pool.query(`INSERT INTO booking_request VALUES ('booking-1', 'Solicitud Ficticia 1', 'Contacto Ficticio', 'solicitud1@example.invalid'), ('booking-2', 'Solicitud Ficticia 2', 'Contacto Ficticio', 'solicitud2@example.invalid'), ('booking-3', 'Solicitud Ficticia 3', 'Contacto Ficticio', 'solicitud3@example.invalid')`)
    await pool.query(`INSERT INTO clinic_settings VALUES ('clinic', 'Clínica de Demostración Ficticia', 'doctor-1')`)
    await pool.query(`INSERT INTO guardian_grant VALUES ('child-1', 'guardian-1', 'Representante ficticio'), ('child-2', 'guardian-1', 'Representante ficticio')`)
  })

  afterAll(async () => {
    await pool.end()
    await admin.query(`DROP DATABASE ${database} WITH (FORCE)`)
    await admin.end()
  })

  it('renames only known demo records and keeps family names consistent across appointments and requests', async () => {
    await renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)
    expect(await rows('patient', 'id, name')).toEqual([
      { id: 'child-1', name: 'Ana Sofía Moreno Ruiz' },
      { id: 'child-2', name: 'Mateo Moreno Ruiz' },
      { id: 'unrelated', name: 'Paciente ajeno' }
    ])
    expect(await rows('appointment', 'id, name, contact')).toEqual([
      { id: 'appointment-1', name: 'Ana Sofía Moreno Ruiz', contact: 'familiar@example.invalid' },
      { id: 'appointment-2', name: 'Mateo Moreno Ruiz', contact: 'familiar@example.invalid' },
      { id: 'custom', name: 'Otra cita', contact: 'Otra persona' }
    ])
    expect((await rows('booking_request', 'id, child_name, guardian_name, email')).map(row => [row.child_name, row.guardian_name, row.email])).toEqual([
      ['Lucía Cárdenas', 'Paula Cárdenas', 'solicitud1@example.invalid'],
      ['Thiago Ponce', 'José Ponce', 'solicitud2@example.invalid'],
      ['Sara Viteri', 'Gabriela Viteri', 'solicitud3@example.invalid']
    ])
    expect((await rows('"user"', 'id, name')).map(row => row.name)).toEqual(['Adelita Paredes', 'Andrea Salazar', 'María Fernanda Ruiz', 'Daniela Vera', 'Otro usuario'])
    expect(await rows('clinic_settings', 'id, name')).toEqual([{ id: 'clinic', name: 'Clínica Infantil del Río · Demo' }])
    expect((await pool.query('SELECT relationship FROM guardian_grant ORDER BY patient_id')).rows.map(row => row.relationship)).toEqual(['Madre', 'Madre'])
    await renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)
    expect((await rows('patient', 'id, name'))[0]?.name).toBe('Ana Sofía Moreno Ruiz')
  })

  it('refuses edited demo names and rolls back earlier changes', async () => {
    await pool.query(`UPDATE booking_request SET guardian_name = 'Nombre editado' WHERE id = 'booking-3'`)
    await pool.query(`UPDATE patient SET name = 'Nube de Papel Uno' WHERE id = 'child-1'`)
    await expect(renameDemoDisplayNames(pool, childIds, userIds, appointmentIds, bookingIds)).rejects.toThrow(/modified demo/i)
    expect((await rows('patient', 'id, name'))[0]?.name).toBe('Nube de Papel Uno')
  })
})

import type { Pool } from 'pg'

export const childNames = [
  'Ana Sofía Moreno Ruiz', 'Mateo Moreno Ruiz', 'Valentina Moreno Ruiz', 'Nicolás Moreno Ruiz',
  'Emilia Vega Vera', 'Samuel Vega Vera', 'Camila Vega Vera', 'Martín Vega Vera'
]
export const staffNames = ['Andrea Salazar', 'Adelita Paredes', 'María Fernanda Ruiz', 'Daniela Vera']
export const bookingNames = [
  { child: 'Lucía Cárdenas', guardian: 'Paula Cárdenas' },
  { child: 'Thiago Ponce', guardian: 'José Ponce' },
  { child: 'Sara Viteri', guardian: 'Gabriela Viteri' }
]
export const clinicName = 'Clínica Infantil del Río · Demo'

const oldChildNames = [
  'Nube de Papel Uno', 'Cometa de Cartón Dos', 'Luna de Fieltro Tres', 'Robot de Papel Cuatro',
  'Estrella de Cartón Cinco', 'Dragón de Tela Seis', 'Mariposa de Papel Siete', 'Planeta de Cartón Ocho'
]
const oldStaffNames = ['Doctora de Demostración', 'Asistente de Demostración', 'Familia Ficticia Uno', 'Familia Ficticia Dos']

export async function renameDemoDisplayNames(pool: Pool, childIds: string[], userIds: string[], appointmentIds: string[], bookingIds: string[]) {
  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    const update = async (table: string, id: string, changes: Record<string, [string, string]>, guard?: Record<string, string>) => {
      const columns = [...Object.keys(changes), ...Object.keys(guard ?? {})]
      const result = await client.query<Record<string, string>>(`SELECT ${columns.join(', ')} FROM ${table} WHERE id = $1 FOR UPDATE`, [id])
      if (!result.rows.length) return
      const row = result.rows[0]!
      if (Object.entries(guard ?? {}).some(([column, value]) => row[column] !== value)
        || Object.entries(changes).some(([column, [oldValue, newValue]]) => row[column] !== oldValue && row[column] !== newValue)) {
        throw new Error(`Modified demo record in ${table}; refusing to rename ${id}`)
      }
      const pending = Object.entries(changes).filter(([column, [, newValue]]) => row[column] !== newValue)
      if (pending.length) await client.query(`UPDATE ${table} SET ${pending.map(([column], index) => `${column} = $${index + 2}`).join(', ')} WHERE id = $1`, [id, ...pending.map(([, [, newValue]]) => newValue)])
    }
    for (const [index, id] of childIds.entries()) await update('patient', id, { name: [oldChildNames[index]!, childNames[index]!] })
    for (const [index, id] of userIds.entries()) await update('"user"', id, { name: [oldStaffNames[index]!, staffNames[index]!] })
    for (const [index, id] of appointmentIds.entries()) {
      const childIndex = index % childIds.length
      await update('appointment', id, { name: [oldChildNames[childIndex]!, childNames[childIndex]!], contact: ['Contacto ficticio', childIndex < 4 ? 'familiar@example.invalid' : 'familiar2@example.invalid'] }, { patient_id: childIds[childIndex]! })
    }
    for (const [index, id] of childIds.entries()) {
      const guardianId = userIds[index < 4 ? 2 : 3]!
      const row = await client.query<{ relationship: string }>('SELECT relationship FROM guardian_grant WHERE patient_id = $1 AND guardian_id = $2 FOR UPDATE', [id, guardianId])
      if (row.rows.length) {
        const relationship = row.rows[0]!.relationship
        if (relationship !== 'Representante ficticio' && relationship !== 'Madre') throw new Error(`Modified demo grant; refusing to rename ${id}`)
        if (relationship !== 'Madre') await client.query('UPDATE guardian_grant SET relationship = $1 WHERE patient_id = $2 AND guardian_id = $3', ['Madre', id, guardianId])
      }
    }
    for (const [index, id] of bookingIds.entries()) await update('booking_request', id, {
      child_name: [`Solicitud Ficticia ${index + 1}`, bookingNames[index]!.child],
      guardian_name: ['Contacto Ficticio', bookingNames[index]!.guardian]
    }, { email: `solicitud${index + 1}@example.invalid` })
    await update('clinic_settings', 'clinic', { name: ['Clínica de Demostración Ficticia', clinicName] }, { updated_by: userIds[0]! })
    await client.query('COMMIT')
  } catch (error) {
    await client.query('ROLLBACK')
    throw error
  } finally {
    client.release()
  }
}

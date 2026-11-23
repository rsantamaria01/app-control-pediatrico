import { describe, expect, it } from 'vitest'
import { validDemoIdentity } from '../../scripts/demo-names'

describe('demo reset identity guard', () => {
  it('accepts only original or renamed seed identities', () => {
    expect(validDemoIdentity('Nube de Papel Uno', 'Nube de Papel Uno', 'Ana Sofía Moreno Ruiz')).toBe(true)
    expect(validDemoIdentity('Ana Sofía Moreno Ruiz', 'Nube de Papel Uno', 'Ana Sofía Moreno Ruiz')).toBe(true)
    expect(validDemoIdentity('Nombre editado', 'Nube de Papel Uno', 'Ana Sofía Moreno Ruiz')).toBe(false)
    expect(validDemoIdentity('Otra persona', 'Familia Ficticia Uno', 'María Fernanda Ruiz')).toBe(false)
  })
})

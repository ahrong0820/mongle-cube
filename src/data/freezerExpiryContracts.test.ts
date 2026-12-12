import { describe, expect, it } from 'vitest'
import { HOUSEHOLD_EXPIRY_DAYS, SOON_HOURS } from '../lib/date'
import sql from '../../supabase/migrations/202612120001_freezer_expiry_30_days.sql?raw'

describe('30일 냉동 관리 기준 DB 계약', () => {
  it('프런트와 DB가 정확히 720시간이며 임박은 72시간 유지', () => {
    expect(HOUSEHOLD_EXPIRY_DAYS).toBe(30)
    expect(SOON_HOURS).toBe(72)
    expect(sql).toContain("interval '720 hours'")
    expect(sql).toContain("new.prepared_at is distinct from old.prepared_at")
  })
  it('유효한 잔여 냉동분만 이전하고 과거 배치의 기한을 보존', () => {
    expect(sql).toContain("new.expires_at := old.expires_at")
    expect(sql).toContain("where deleted_at is null")
    expect(sql).toContain("and quantity > 0")
    expect(sql).toContain("and expires_at > pg_catalog.now()")
    expect(sql).toContain("and expires_at = prepared_at + interval '336 hours'")
    expect(sql).not.toMatch(/update public\.consumption_records/i)
    expect(sql).not.toMatch(/update public\.meal_preparations/i)
  })
})

/* cal_store.c —— 校准值的 A/B 双份存储。每份是一个 32 字节的 Flash 字（H7 最小写入单位 256 位）。 */
#include <stddef.h>
#include <string.h>
#include "main.h"
#include "app_config.h"
#include "cal_store.h"

#define CAL_MAGIC 0x314C4143u   /* "CAL1" */

typedef struct {
  uint32_t magic;
  uint32_t seq;          /* 每写一次加 1，启动时取大的 */
  float gain_db;
  float dt_us;
  float m;
  uint32_t fw_version;
  uint32_t reserved;
  uint32_t crc;          /* 前 28 字节的 CRC32 */
} cal_record_t;

_Static_assert(sizeof(cal_record_t) == 32, "一份记录正好是一个 Flash 字");

static uint32_t crc32(const void *data, uint32_t len)
{
  const uint8_t *p = data;
  uint32_t c = 0xFFFFFFFFu;
  while (len--) {
    c ^= *p++;
    for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320u & (0u - (c & 1u)));
  }
  return ~c;
}

static bool read_slot(uint32_t addr, cal_record_t *r)
{
  SCB_InvalidateDCache_by_Addr((uint32_t *)addr, sizeof(cal_record_t));   /* Flash 刚写过时缓存里可能是旧的 */
  memcpy(r, (const void *)addr, sizeof(*r));
  return r->magic == CAL_MAGIC && r->crc == crc32(r, offsetof(cal_record_t, crc));
}

void cal_store_load(cal_values_t *v)
{
  cal_record_t a, b;
  bool va = read_slot(CAL_SECTOR_A_ADDR, &a);
  bool vb = read_slot(CAL_SECTOR_B_ADDR, &b);
  const cal_record_t *r = NULL;
  if (va && vb) r = (a.seq >= b.seq) ? &a : &b;
  else if (va) r = &a;
  else if (vb) r = &b;
  if (r) {
    v->gain_db = r->gain_db;
    v->dt_us = r->dt_us;
    v->m = r->m;
    v->valid = true;
  } else {
    v->gain_db = v->dt_us = v->m = 0.0f;
    v->valid = false;
  }
}

bool cal_store_save(float gain_db, float dt_us, float m)
{
  cal_record_t a, b;
  bool va = read_slot(CAL_SECTOR_A_ADDR, &a);
  bool vb = read_slot(CAL_SECTOR_B_ADDR, &b);
  uint32_t seq = 0;
  if (va) seq = a.seq;
  if (vb && b.seq > seq) seq = b.seq;

  /* 写到旧的（或坏的）那一份，另一份保持不动：写到一半掉电，还有上一次的值 */
  bool use_a = !va || (vb && a.seq <= b.seq);
  uint32_t addr = use_a ? CAL_SECTOR_A_ADDR : CAL_SECTOR_B_ADDR;
  uint32_t sector = use_a ? CAL_SECTOR_A : CAL_SECTOR_B;

  static cal_record_t rec __attribute__((aligned(32)));
  memset(&rec, 0, sizeof(rec));
  rec.magic = CAL_MAGIC;
  rec.seq = seq + 1u;
  rec.gain_db = gain_db;
  rec.dt_us = dt_us;
  rec.m = m;
  rec.fw_version = FW_VERSION;
  rec.crc = crc32(&rec, offsetof(cal_record_t, crc));

  bool ok = false;
  HAL_FLASH_Unlock();
  FLASH_EraseInitTypeDef e = {0};
  e.TypeErase = FLASH_TYPEERASE_SECTORS;
  e.Banks = FLASH_BANK_2;
  e.Sector = sector;
  e.NbSectors = 1;
  e.VoltageRange = FLASH_VOLTAGE_RANGE_3;
  uint32_t err = 0;
  if (HAL_FLASHEx_Erase(&e, &err) == HAL_OK &&
      HAL_FLASH_Program(FLASH_TYPEPROGRAM_FLASHWORD, addr, (uint32_t)&rec) == HAL_OK) {
    ok = true;
  }
  HAL_FLASH_Lock();

  cal_record_t chk;
  return ok && read_slot(addr, &chk) && chk.seq == rec.seq;
}

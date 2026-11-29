const developments = [
  ['Аяла бағы', 'Астана', 'Есіл ауданы', 610000, '1545324418-cc1a3fa10c00'],
  ['Көкжиек', 'Астана', 'Нұра ауданы', 545000, '1600607687939-ce8a6c25118c'],
  ['Самал ауласы', 'Алматы', 'Бостандық ауданы', 770000, '1600566752355-35792bedcfea'],
  ['Тау самалы', 'Алматы', 'Медеу ауданы', 910000, '1600573472591-ee6b68d14c68'],
  ['Жайлау', 'Шымкент', 'Қаратау ауданы', 410000, '1605276374104-dee2a0ed3cd6'],
  ['Жаңа белес', 'Астана', 'Алматы ауданы', 490000, '1560448204-e02f11c3d0e2'],
  ['Арша мекені', 'Алматы', 'Наурызбай ауданы', 595000, '1600210492486-724fe5c67fb0'],
  ['Шұғыла бағы', 'Шымкент', 'Әл-Фараби ауданы', 465000, '1600607687920-4e2a09cf159d'],
  ['Кең дала', 'Қарағанды', 'Қазыбек би ауданы', 385000, '1600566753086-00f18fb6b3ea'],
  ['Ақжайық', 'Атырау', 'Жайық жағалауы', 510000, '1600047509807-ba8f99d2cdde'],
];

export async function seedDemoHousing(client) {
  const areas = [37, 48, 63, 82, 106];
  const layouts = ['ықшам', 'кең асүйлі', 'отбасылық', 'бұрыштық', 'террасалы'];
  const offers = developments.flatMap(([name, city, district, baseRate, photo], development) =>
    areas.map((area, variant) => {
      const square = baseRate + variant * 11000;
      return {
        demo_key: `stroy-v1-${development + 1}-${variant + 1}`,
        name: `${name} · ${area} м²`, city, address: district,
        description: `${area} м², ${variant + 1} бөлме, ${layouts[variant]} жоспар. Каталогты таныстыруға арналған үлгі. Сурет пен баға иллюстрациялық.`,
        image_url: `https://images.unsplash.com/photo-${photo}?auto=format&fit=crop&w=960&q=80`,
        price_from: Math.round(area * square / 100000) * 100000,
        price_per_m2: square, completion_year: 2025 + (development % 2), rooms: [variant + 1],
      };
    }));
  await client.query(`INSERT INTO housing_listings
      (demo_key,name,city,address,description,image_url,price_from,price_per_m2,completion_year,rooms,published)
    SELECT demo_key,name,city,address,description,image_url,price_from,price_per_m2,completion_year,rooms,true
    FROM jsonb_to_recordset($1::jsonb) AS demo(demo_key text,name text,city text,address text,description text,
      image_url text,price_from bigint,price_per_m2 bigint,completion_year int,rooms int[])
    ON CONFLICT (demo_key) DO NOTHING`, [JSON.stringify(offers)]);
}

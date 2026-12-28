class BdCatalogItem {
  const BdCatalogItem({
    required this.nameBn,
    required this.nameEn,
    required this.unit,
    required this.defaultSellingPrice,
    required this.defaultPurchasePrice,
    required this.categoryTag,
  });

  final String nameBn;
  final String nameEn;
  final String unit;
  final double defaultSellingPrice;
  final double defaultPurchasePrice;
  final String categoryTag;
}

const List<BdCatalogItem> bdCommonProductCatalog = [
  // Grocery / General
  BdCatalogItem(
    nameBn: 'মিনিকেট চাল',
    nameEn: 'Miniket Rice',
    unit: 'kg',
    defaultSellingPrice: 75,
    defaultPurchasePrice: 68,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'নাজিরশাইল চাল',
    nameEn: 'Nazirshail Rice',
    unit: 'kg',
    defaultSellingPrice: 82,
    defaultPurchasePrice: 74,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'মসুর ডাল (দেশি)',
    nameEn: 'Deshi Lentils (Mosur Dal)',
    unit: 'kg',
    defaultSellingPrice: 140,
    defaultPurchasePrice: 128,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'সয়াবিন তেল (১ লিটার)',
    nameEn: 'Soybean Oil (1L)',
    unit: 'bottle',
    defaultSellingPrice: 168,
    defaultPurchasePrice: 158,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'সয়াবিন তেল (৫ লিটার)',
    nameEn: 'Soybean Oil (5L)',
    unit: 'bottle',
    defaultSellingPrice: 818,
    defaultPurchasePrice: 780,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'চিনি',
    nameEn: 'Sugar',
    unit: 'kg',
    defaultSellingPrice: 135,
    defaultPurchasePrice: 125,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'আয়োডিনযুক্ত লবণ (১ কেজি)',
    nameEn: 'Iodized Salt (1kg)',
    unit: 'pack',
    defaultSellingPrice: 40,
    defaultPurchasePrice: 34,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'আটা (২ কেজি)',
    nameEn: 'Atta Flour (2kg)',
    unit: 'pack',
    defaultSellingPrice: 115,
    defaultPurchasePrice: 102,
    categoryTag: 'মুদি / Grocery',
  ),
  BdCatalogItem(
    nameBn: 'লাক্স সাবান',
    nameEn: 'Lux Soap',
    unit: 'pcs',
    defaultSellingPrice: 60,
    defaultPurchasePrice: 52,
    categoryTag: 'টয়লেট্রিজ / Toiletries',
  ),
  BdCatalogItem(
    nameBn: 'লাইফবয় সাবান',
    nameEn: 'Lifebuoy Soap',
    unit: 'pcs',
    defaultSellingPrice: 55,
    defaultPurchasePrice: 48,
    categoryTag: 'টয়লেট্রিজ / Toiletries',
  ),
  BdCatalogItem(
    nameBn: 'হুইল পাউডার (৫০০ গ্রাম)',
    nameEn: 'Wheel Detergent (500g)',
    unit: 'pack',
    defaultSellingPrice: 75,
    defaultPurchasePrice: 66,
    categoryTag: 'টয়লেট্রিজ / Toiletries',
  ),
  BdCatalogItem(
    nameBn: 'ডিম (হালি / ৪ পিস)',
    nameEn: 'Eggs (4 pcs)',
    unit: 'pack',
    defaultSellingPrice: 52,
    defaultPurchasePrice: 46,
    categoryTag: 'মুদি / Grocery',
  ),
  // Pharmacy
  BdCatalogItem(
    nameBn: 'নাপা ৫০০ মি.গ্রা. (পাতা)',
    nameEn: 'Napa 500mg (Strip)',
    unit: 'strip',
    defaultSellingPrice: 12,
    defaultPurchasePrice: 10,
    categoryTag: 'ফার্মেসি / Pharmacy',
  ),
  BdCatalogItem(
    nameBn: 'সেকলো ২০ মি.গ্রা. (পাতা)',
    nameEn: 'Seclo 20mg (Strip)',
    unit: 'strip',
    defaultSellingPrice: 60,
    defaultPurchasePrice: 50,
    categoryTag: 'ফার্মেসি / Pharmacy',
  ),
  BdCatalogItem(
    nameBn: 'ওরস্যালাইন-এন (প্যাকেট)',
    nameEn: 'Orsaline-N (Sachet)',
    unit: 'pcs',
    defaultSellingPrice: 6,
    defaultPurchasePrice: 5,
    categoryTag: 'ফার্মেসি / Pharmacy',
  ),
  // Stationery
  BdCatalogItem(
    nameBn: 'বলপেন (ম্যাটাডোর)',
    nameEn: 'Ballpoint Pen (Matador)',
    unit: 'pcs',
    defaultSellingPrice: 10,
    defaultPurchasePrice: 7,
    categoryTag: 'স্টেশনারি / Stationery',
  ),
  BdCatalogItem(
    nameBn: 'এক্সারসাইজ খাতা (১২০ পৃষ্ঠা)',
    nameEn: 'Exercise Notebook (120p)',
    unit: 'pcs',
    defaultSellingPrice: 50,
    defaultPurchasePrice: 38,
    categoryTag: 'স্টেশনারি / Stationery',
  ),
];

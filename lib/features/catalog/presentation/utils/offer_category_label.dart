/// Offers are surfaced from discounted menu items, independent of category names.
bool isOfferCategoryLabel(String arabic, String english) =>
    const {'عروض', 'العروض'}.contains(arabic.trim()) ||
    const {'offers', 'special offers', 'deals'}.contains(english.trim().toLowerCase());

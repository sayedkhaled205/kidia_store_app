"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { JSDOM } = require("jsdom");
const createJQuery = require("jquery");

const pluginRoot = path.resolve(__dirname, "..");
const recommendationSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "catalog", "presentation", "widgets", "catalog_recommendations.dart"), "utf8");

function readAsset(name) {
  return fs.readFileSync(path.join(pluginRoot, "admin", "assets", name), "utf8");
}

function input(name, value, extra = "") {
  return `<input name="blocks[0][settings][${name}]" value="${value}" ${extra}>`;
}

function mediaField(name, value, inputClass, buttonClass, previewClass) {
  return `<div class="mobishop-builder-field mobishop-builder-field--media">
    <input type="url" class="${inputClass}" name="blocks[0][settings][${name}]" value="${value}">
    <button type="button" class="${buttonClass}">Select image</button>
    <img class="${previewClass}" src="${value}" alt="">
  </div>`;
}

function homeBlock(type, index, settings, name = type) {
  const category = ["hero_slider", "image_banner", "banner_grid", "video_banner"].includes(type)
    ? "hero-banners"
    : ["category_grid", "product_carousel", "product_grid", "brand_carousel", "bundle_collection"].includes(type)
      ? "products"
      : "content";
  return `
    <div class="mobishop-builder-block is-collapsed" data-type="${type}" data-library-id="${type}_${index}" data-element-category="${category}">
      <div class="mobishop-builder-block__header">
        <span class="mobishop-builder-drag"></span>
        <strong class="mobishop-block-name">${name}</strong>
        <span class="mobishop-builder-status mobishop-builder-status--published">Published</span>
        <button type="button" class="mobishop-toggle-block-settings">Toggle</button>
        <button type="button" class="mobishop-duplicate-block">Duplicate</button>
        <button type="button" class="mobishop-delete-block">Remove</button>
      </div>
      <div class="mobishop-builder-block__body">
        <input class="mobishop-block-id" name="blocks[${index}][id]" value="${type}_${index}">
        <input class="mobishop-block-library-id" name="blocks[${index}][library_id]" value="${type}_${index}">
        <input class="mobishop-block-source-library-id" name="blocks[${index}][source_library_id]" value="">
        <input class="mobishop-block-create-intent" name="blocks[${index}][create_intent]" value="0">
        <input class="mobishop-block-type" name="blocks[${index}][type]" value="${type}">
        <input class="mobishop-block-order" name="blocks[${index}][order]" value="${index + 1}">
        <input class="mobishop-block-status" name="blocks[${index}][status]" value="published">
        <div class="mobishop-builder-essentials">
          <div class="mobishop-builder-field mobishop-builder-field--name"><input class="mobishop-block-name-input" name="blocks[${index}][name]" value="${name}"></div>
          <div class="mobishop-builder-field mobishop-builder-field--enabled"><input type="checkbox" name="blocks[${index}][enabled]" value="1" checked></div>
          <div class="mobishop-builder-field mobishop-builder-field--visibility"><select class="mobishop-block-status-select"><option value="published" selected>Published</option><option value="draft">Draft</option></select></div>
        </div>
        <div class="mobishop-builder-inline-settings">
          <div class="mobishop-builder-settings-heading">Element Settings</div>
          <div class="mobishop-builder-settings-content">${settings.replaceAll("blocks[0]", `blocks[${index}]`)}</div>
        </div>
      </div>
    </div>`;
}

function homeMarkup() {
  const heroItem = `
    <div class="mobishop-hero-block-item">
      <input name="blocks[0][settings][items][0][id]" value="slide_1">
      <input type="checkbox" name="blocks[0][settings][items][0][enabled]" value="1" checked>
      <input class="mobishop-hero-block-image-url" name="blocks[0][settings][items][0][image_url]" value="https://example.com/hero.jpg">
      <input name="blocks[0][settings][items][0][title]" value="Summer">
      <input name="blocks[0][settings][items][0][subtitle]" value="New collection">
      <button type="button" class="mobishop-select-hero-block-image">Select</button>
      <button type="button" class="mobishop-remove-hero-block-item">Remove slide</button>
      <img class="mobishop-hero-block-image-preview" alt="">
    </div>`;
  const heroTemplate = heroItem
    .replaceAll("[0][id]", "[__ITEM_INDEX__][id]")
    .replaceAll("[0][enabled]", "[__ITEM_INDEX__][enabled]")
    .replaceAll("[0][image_url]", "[__ITEM_INDEX__][image_url]")
    .replaceAll("[0][title]", "[__ITEM_INDEX__][title]")
    .replaceAll("[0][subtitle]", "[__ITEM_INDEX__][subtitle]")
    .replace("slide_1", "");
  const repeatableItem = `
    <div class="mobishop-repeatable-item">
      <div class="mobishop-builder-field mobishop-builder-field--media">
        <input class="mobishop-media-url" name="blocks[0][settings][items][0][image_url]" value="https://example.com/tile.jpg">
        <button type="button" class="mobishop-select-media">Select</button>
        <img class="mobishop-media-preview" src="https://example.com/tile.jpg" alt="">
      </div>
      <input name="blocks[0][settings][items][0][label]" value="Kids">
      <input name="blocks[0][settings][items][0][title]" value="Summer">
      <button type="button" class="mobishop-remove-repeatable-item">Remove item</button>
    </div>`;
  const repeatableTemplate = repeatableItem.replaceAll("[items][0]", "[items][__ITEM_INDEX__]");

  const blocks = [
    homeBlock("app_header", 0, `${mediaField("logo_url", "https://example.com/logo.png", "mobishop-app-header-logo-url", "mobishop-select-app-header-logo", "mobishop-media-preview mobishop-app-header-logo-preview")}${input("title", "MobiShop")}${input("subtitle", "Kids store")}${input("height", "64")}${input("logo_height", "38")}${input("title_color", "#1F2933")}${input("icon_color", "#1F2933")}<input type="checkbox" name="blocks[0][settings][show_search]" value="1" checked><input type="checkbox" name="blocks[0][settings][show_cart]" value="1" checked><input type="checkbox" name="blocks[0][settings][show_account]" value="1">`),
    homeBlock("hero_slider", 1, `${input("aspect_ratio", "1.8")}<div class="mobishop-hero-block-items">${heroItem}</div><button type="button" class="mobishop-add-hero-block-item">Add Slide</button><script type="text/html" class="tmpl-mobishop-hero-block-item">${heroTemplate}</script>`),
    homeBlock("category_grid", 2, `${input("title", "Categories")}${input("columns", "4")}${input("limit", "4")}${input("gap", "12")}${input("row_gap", "12")}<select name="blocks[0][settings][layout]"><option value="grid" selected>Grid</option><option value="compact">Compact</option><option value="cards">Cards</option><option value="carousel">Carousel</option><option value="editorial_mosaic">Mosaic</option><option value="full_width_banners">Banners</option></select><select name="blocks[0][settings][items_alignment]"><option value="right">Right</option><option value="center" selected>Center</option><option value="left">Left</option></select>${input("margin_top", "0")}${input("margin_bottom", "0")}${input("margin_horizontal", "0")}${input("padding_vertical", "0")}${input("padding_horizontal", "0")}${input("block_radius", "0")}${input("content_scale", "100")}<input type="color" name="blocks[0][settings][block_background]" value="#ffffff"><input type="checkbox" name="blocks[0][settings][show_names]" value="1" checked>`),
    homeBlock("image_banner", 3, `${mediaField("image_url", "https://example.com/banner.jpg", "mobishop-banner-image-url", "mobishop-select-banner-image", "mobishop-banner-image-preview")}${input("aspect_ratio", "2.4")}${input("border_radius", "18")}<div class="mobishop-builder-field"><select name="blocks[0][settings][action_type]"><option value="product" selected>Product</option><option value="category">Category</option></select></div><div class="mobishop-builder-field"><label>Action Value</label>${input("action_value", "12")}</div>`),
    homeBlock("product_carousel", 4, `${input("title", "Latest")}${input("limit", "3")}`),
    homeBlock("product_grid", 5, `${input("title", "Offers")}${input("columns", "2")}${input("limit", "4")}`),
    homeBlock("section_header", 6, `${input("title", "Featured")}${input("subtitle", "Chosen for you")}${input("view_all_label", "View all")}<input type="checkbox" name="blocks[0][settings][show_view_all]" value="1" checked>`),
    homeBlock("brand_carousel", 7, `${input("title", "Brands")}${input("limit", "4")}`),
    homeBlock("promo_strip", 8, `${input("text", "Free delivery", 'class="promo-text"')}${input("background_color", "#4f9f8f")}${input("text_color", "#ffffff")}`),
    homeBlock("coupon_banner", 9, `${input("title", "Save now")}${input("description", "Special offer")}${input("coupon_code", "MOBISHOP20")}${mediaField("image_url", "https://example.com/coupon.jpg", "mobishop-media-url", "mobishop-select-media", "mobishop-media-preview")}`),
    homeBlock("countdown", 10, `${input("title", "Ends soon")}${input("ends_at", "2030-01-01T00:00")}`),
    homeBlock("video_banner", 11, `${input("video_url", "https://example.com/video.mp4")}${mediaField("poster_url", "https://example.com/poster.jpg", "mobishop-media-url", "mobishop-select-media", "mobishop-media-preview")}${input("aspect_ratio", "1.8")}`),
    homeBlock("text_block", 12, `${input("title", "Welcome")}<textarea name="blocks[0][settings][content]">Hello families</textarea>${input("alignment", "right")}${input("background", "#ffffff")}${input("text_color", "#111111")}`),
    homeBlock("divider", 13, `${input("color", "#e5e7eb")}${input("thickness", "1")}${input("margin", "12")}`),
    homeBlock("spacer", 14, input("height", "24")),
    homeBlock("quick_links", 15, `${input("title", "Shop by age")}${input("layout", "carousel")}${input("columns", "4")}<div class="mobishop-repeatable-items">${repeatableItem}</div><button type="button" class="mobishop-add-repeatable-item">Add Link</button><script type="text/html" class="tmpl-mobishop-repeatable-item">${repeatableTemplate}</script>`),
    homeBlock("banner_grid", 16, `${input("title", "Collections")}${input("layout", "featured")}${input("columns", "2")}${input("aspect_ratio", "1")}<div class="mobishop-repeatable-items">${repeatableItem}</div><button type="button" class="mobishop-add-repeatable-item">Add Banner</button><script type="text/html" class="tmpl-mobishop-repeatable-item">${repeatableTemplate}</script>`),
    homeBlock("bundle_collection", 17, `${input("title", "Bundles selected for you")}${input("subtitle", "Save more together")}${input("layout", "carousel")}${input("columns", "2")}${input("limit", "4")}`),
  ].join("");

  const createTemplate = homeBlock("spacer", 987654321, input("height", "32"), "__BLOCK_NAME__")
    .replaceAll("spacer_987654321", "__BLOCK_ID__")
    .replaceAll("987654322", "__ORDER__")
    .replaceAll("987654321", "__INDEX__");

  return `<!doctype html><html><body>
    <button id="mobishop-add-element" type="button">Add Element</button>
    <button id="mobishop-collapse-all" type="button">Collapse All</button>
    <button id="mobishop-expand-all" type="button">Expand All</button>
    <div id="mobishop-element-picker" hidden aria-hidden="true">
      <nav class="mobishop-element-category-filter">
        <button type="button" data-mobishop-element-category="all">All</button>
        <button type="button" data-mobishop-element-category="products">Products</button>
      </nav>
      <div class="mobishop-element-group" data-element-category="layout">Layout</div>
      <div class="mobishop-element-group" data-element-category="products">Products</div>
      <button type="button" class="mobishop-create-element" data-block-type="spacer" data-block-label="Spacer">Create Spacer</button>
    </div>
    <input id="mobishop-element-picker-search"><div id="mobishop-element-picker-no-results" hidden></div>
    <form id="mobishop-home-builder-form"><input id="mobishop-home-builder-payload"><div id="mobishop-home-builder">${blocks}</div></form>
    <div id="mobishop-preview-content"></div>
    <script type="text/html" id="tmpl-mobishop-block-spacer">${createTemplate}</script>
  </body></html>`;
}

function click(window, element) {
  element.dispatchEvent(new window.MouseEvent("click", { bubbles: true, cancelable: true }));
}

function runHomeBuilderTest() {
  const dom = new JSDOM(homeMarkup(), { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const { window } = dom;
  const builderCss = readAsset("home-builder.css");
  const adminThemeCss = readAsset("admin-theme.css");
  const adminPhp = fs.readFileSync(path.join(pluginRoot, "admin", "class-mobishop-admin.php"), "utf8");
  let mediaOpenCount = 0;
  window.HTMLElement.prototype.scrollIntoView = function () {};
  window.confirm = () => true;
  window.wp = {
    media() {
      let selectCallback = function () {};
      return {
        on(event, callback) { if (event === "select") selectCallback = callback; },
        open() { mediaOpenCount += 1; selectCallback(); },
        state() {
          return { get() { return { first() { return { toJSON() { return { url: `https://example.com/selected-${mediaOpenCount}.jpg` }; } }; } }; } };
        },
      };
    },
  };
  window.mobishopHomeBuilder = {
    labels: { copySuffix: " Copy" },
    actionChoices: {
      product: [{ value: "11", label: "Pink Kids Set" }, { value: "12", label: "Blue Kids Set" }],
      category: [{ value: "1", label: "Clothes" }, { value: "2", label: "Toys" }],
    },
    previewBlocks: [
      {
        id: "category_grid_2",
        type: "category_grid",
        data: {
          title: "Categories",
          items: [
            { id: 1, name: "Clothes", image_url: "https://example.com/clothes.jpg" },
            { id: 2, name: "Toys", image_url: "https://example.com/toys.jpg" },
            { id: 3, name: "Shoes", image_url: "https://example.com/shoes.jpg" },
            { id: 4, name: "Baby", image_url: "https://example.com/baby.jpg" },
          ],
        },
      },
      {
        id: "product_carousel_4",
        type: "product_carousel",
        data: {
          title: "Latest",
          show_view_all: true,
          items: [
            { id: 11, name: "Pink Kids Set", image_url: "https://example.com/product-1.jpg", price: "450", regular_price: "520", currency_symbol: "ج.م", in_stock: true, badge: "Sale" },
            { id: 12, name: "Blue Kids Set", image_url: "https://example.com/product-2.jpg", price: "390", regular_price: null, currency_symbol: "ج.م", in_stock: true, badge: null },
            { id: 13, name: "Baby Dress", image_url: "https://example.com/product-3.jpg", price: "300", regular_price: null, currency_symbol: "ج.م", in_stock: false, badge: null },
          ],
        },
      },
      {
        id: "product_grid_5",
        type: "product_grid",
        data: {
          title: "Offers",
          items: [
            { id: 21, name: "Summer Outfit", image_url: "https://example.com/product-4.jpg", price: "275", regular_price: "350", currency_symbol: "ج.م", in_stock: true, badge: "Sale" },
            { id: 22, name: "Cotton T-shirt", image_url: "https://example.com/product-5.jpg", price: "220", regular_price: null, currency_symbol: "ج.م", in_stock: true, badge: null },
          ],
        },
      },
      {
        id: "brand_carousel_7",
        type: "brand_carousel",
        data: {
          title: "Brands",
          item_width: 92,
          items: [
            { id: 31, name: "MobiShop", logo_url: "https://example.com/brand-1.jpg" },
            { id: 32, name: "Mini", logo_url: "https://example.com/brand-2.jpg" },
          ],
        },
      },
      {
        id: "bundle_collection_17",
        type: "bundle_collection",
        data: {
          title: "Bundles selected for you",
          items: [
            { id: "bundle_1", name: "Complete the look", description: "Choose any two products", discount_value: 10, cta_label: "Customize bundle" },
            { id: "bundle_2", name: "Frequently bought together", description: "A measured product pair", discount_value: 15, cta_label: "Add bundle" },
          ],
        },
      },
    ],
  };
  window.eval(readAsset("home-builder.js"));

  assert.equal(window.mobishopHomeBuilderBooted, true, "Home Builder must boot.");
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block").length, 18, "All 18 element editors must load.");
  assert.equal(window.document.querySelectorAll(".mobishop-builder-essentials").length, 18, "Every editor must use the compact essentials panel.");
  assert.equal(window.document.querySelectorAll(".mobishop-builder-settings-content").length, 18, "Every editor must use the shared settings panel.");
  const actionType = window.document.querySelector('[name="blocks[3][settings][action_type]"]');
  let actionValue = window.document.querySelector('[name="blocks[3][settings][action_value]"]');
  assert.equal(actionValue.tagName, "SELECT", "Product actions must replace Action Value with a product selector.");
  assert.equal(actionValue.value, "12", "The contextual selector must preserve the saved destination.");
  assert.equal(actionValue.closest(".mobishop-builder-field").querySelector("label").textContent, "Product ID", "Product actions must identify the destination as a Product ID.");
  assert.match(actionType.textContent, /Products on sale/, "Every action selector must expose discounted products directly.");
  actionType.value = "category";
  actionType.dispatchEvent(new window.Event("change", { bubbles: true }));
  actionValue = window.document.querySelector('[name="blocks[3][settings][action_value]"]');
  assert.match(actionValue.textContent, /Clothes/, "Category actions must load WooCommerce category choices.");
  assert.match(builderCss, /\.mobishop-builder-wrap\s*\{[\s\S]*?max-width:\s*1380px;/, "The full Builder workspace must keep its original desktop width.");
  assert.match(builderCss, /grid-template-columns:\s*350px minmax\(0, 1fr\)/, "The editor must reserve the larger canonical phone preview without crowding the settings.");
	assert.match(builderCss, /\.mobishop-preview__device\s*\{[\s\S]*?width:\s*304px;[\s\S]*?margin-inline:\s*auto;/, "The Home phone must use the smaller balanced viewport centered beside the element editor.");
	assert.match(builderCss, /\.mobishop-preview\s*\{[\s\S]*?transform:\s*none;/, "The Home phone must remain centered in its reserved preview column on every page.");
	assert.match(builderCss, /\.mobishop-builder-block__header\s*\{[\s\S]*?direction:\s*rtl;/, "Every Home element header must keep its identity on the right.");
	assert.match(builderCss, /\.mobishop-builder-block__actions\s*\{[\s\S]*?direction:\s*rtl;/, "Every Home element must keep Remove, Duplicate, expand, and On/Off in one stable order.");
	assert.doesNotMatch(builderCss, /data-type="product_carousel"[^\{]*\.mobishop-builder-block__actions\s*\{[^}]*direction:\s*ltr;/, "Product Carousel must not reverse the shared element action order.");
  assert.match(builderCss, /\.mobishop-builder-list\s*\{[\s\S]*?display:\s*flex;[\s\S]*?flex-direction:\s*column;/, "Added Home elements must render as compact horizontal rows.");
  assert.match(builderCss, /\.mobishop-builder-block__header\s*\{[\s\S]*?min-height:\s*66px;[\s\S]*?flex-direction:\s*row;/, "Every collapsed Home element must match the compact Header and Footer row pattern.");
  assert.match(builderCss, /\.mobishop-builder-block__icon\s*\{[\s\S]*?width:\s*40px;[\s\S]*?height:\s*40px;/, "Every Home element row must keep a compact, consistent type icon.");
  assert.match(builderCss, /\.mobishop-builder-list\.is-editing > \.mobishop-builder-block:not\(\.is-editing\)[\s\S]*?display:\s*none;/, "Editing an element must replace the rows with its dedicated editor view.");
  assert.match(builderCss, /\.mobishop-element-picker__panel > \.mobishop-element-category-filter/, "Category filters must live at the top of Add Elements.");
  assert.match(readAsset("../pages/home-builder.php"), /Visual[\s\S]*Products[\s\S]*Content[\s\S]*Marketing & Layout/, "Home elements must use the four concise agreed categories.");
  assert.match(readAsset("../templates/block-template.php"), /mobishop-builder-block__icon[\s\S]*mobishop-duplicate-block[\s\S]*mobishop-delete-block[\s\S]*mobishop-toggle-block-settings[\s\S]*mobishop-card-action--toggle/, "Every element row must match the Header action pattern with icon, Duplicate, Remove, expand, and On/Off.");
  assert.doesNotMatch(readAsset("../templates/block-template.php"), /mobishop-builder-block__type|mobishop-builder-block__category/, "The element name must not be repeated below the row title.");
  assert.doesNotMatch(readAsset("../templates/block-template.php"), /mobishop-element-editor__back|Back to Elements/, "Element settings must be controlled only by the row arrow.");
  assert.doesNotMatch(readAsset("home-builder.js"), /target\.closest\("\.mobishop-builder-block__header"\)[\s\S]{0,180}openBlockEditor\(block\)/, "Clicking the element row must not open its editor.");
  assert.match(readAsset("home-builder.js"), /target\.closest\("\.mobishop-toggle-block-settings"\)[\s\S]*block\.classList\.contains\("is-editing"\)[\s\S]*closeBlockEditor\(\)[\s\S]*openBlockEditor\(block\)/, "The row arrow alone must toggle the dedicated editor.");
  assert.doesNotMatch(readAsset("../pages/home-builder.php"), /mobishop-create-element-modal|mobishop-create-element-name|Create and Add/, "Add Elements must not ask for a custom name.");
  assert.match(readAsset("home-builder.js"), /appendTemplate\("tmpl-mobishop-block-" \+ type,\s*type,\s*generateId\(type\),\s*label,\s*true\)/, "Choosing an element type must add it immediately with its default label.");
  assert.match(readAsset("home-builder.js"), /picker\.querySelectorAll\("\.mobishop-element-group"\)[\s\S]*group\.hidden/, "Category buttons must filter the cards inside Add Elements only.");
  assert.match(builderCss, /\.mobishop-builder-grid\s*\{[\s\S]*?repeat\(3, minmax\(0, 1fr\)\)/, "Element settings must keep the original three-column layout.");
  assert.match(builderCss, /--mobishop-field-width:\s*64\.9351%;/, "The wider 77% card must preserve controls at 50% of their original width.");
  assert.match(builderCss, /input\[type="text"\],[\s\S]*?width:\s*var\(--mobishop-field-width\);/, "Settings controls must use the calculated half-original width.");
  assert.match(builderCss, /input\[type="color"\]\s*\{[\s\S]*?width:\s*var\(--mobishop-field-width\);/, "Color controls must use the calculated half-original width.");
  assert.match(adminThemeCss, /--mobishop-settings-control-width:\s*150px;/, "Every Builder must use the shared 150px value-control width.");
  assert.match(adminThemeCss, /--mobishop-settings-control-height:\s*35px;/, "Every Builder must use the shared 35px value-control height.");
  assert.match(adminThemeCss, /@media\s*\(max-width:\s*782px\)[\s\S]*?--mobishop-settings-control-width:\s*100%;/, "Value controls must remain responsive on narrow screens.");
  assert.match(builderCss, /\.mobishop-banner-image-preview,[\s\S]*?height:\s*150px;/, "Large media must be constrained to a compact preview.");
  assert.match(adminPhp, /rest_url\(\s*'mobishop\/v1\/home-layout'\s*\)/, "Home Builder must load preview items from the same Home Layout API used by Flutter.");

  const previewSelectors = [
    ".mobishop-preview-header", ".mobishop-preview-hero", ".mobishop-preview-category-grid",
    ".mobishop-preview-banner", ".mobishop-preview-product-row", ".mobishop-preview-product-grid",
    ".mobishop-preview-section-heading--standalone", ".mobishop-preview-brand-row", ".mobishop-preview-promo",
    ".mobishop-preview-coupon", ".mobishop-preview-countdown", ".mobishop-preview-video",
    ".mobishop-preview-text", ".mobishop-preview-divider", ".mobishop-preview-spacer",
    ".mobishop-preview-quick-links", ".mobishop-preview-banner-grid", ".mobishop-preview-bundle-row",
  ];
  previewSelectors.forEach((selector) => assert.ok(window.document.querySelector(selector), `${selector} must render in the phone preview.`));
  assert.equal(window.document.querySelectorAll(".mobishop-preview-product-row .mobishop-preview-product-card img").length, 3, "Product Carousel must render real API product images.");
  assert.match(window.document.querySelector(".mobishop-preview-product-row .mobishop-preview-product-card").textContent, /Pink Kids Set/, "Product Carousel must render real API product names.");
  assert.match(window.document.querySelector(".mobishop-preview-product-row .mobishop-preview-product-card").textContent, /450 ج\.م/, "Product Carousel must render the same price and currency data as Flutter.");
  assert.equal(window.document.querySelectorAll(".mobishop-preview-product-row .mobishop-preview-sample-image").length, 0, "Product Carousel must not use empty placeholder squares when API items exist.");
  assert.ok(window.document.querySelector(".mobishop-preview-product-grid .mobishop-preview-product-card img"), "Product Grid must render real API product cards.");
  assert.ok(window.document.querySelector(".mobishop-preview-category-card img"), "Category Grid must render real API category images.");
  assert.ok(window.document.querySelector(".mobishop-preview-brand-card img"), "Brand Carousel must render real API brand logos.");

  const categoryBlock = window.document.querySelector('[data-type="category_grid"]');
  const categoryFrame = () => window.document.querySelector('[data-preview-block="category_grid_2"]');
  const categoryGrid = () => categoryFrame().querySelector('.mobishop-preview-category-grid');
  const rowGap = categoryBlock.querySelector('[name$="[settings][row_gap]"]');
  rowGap.value = "27";
  rowGap.dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(categoryGrid().style.rowGap, "27px", "Category Row Gap must update only the spacing between rows.");
  const categoryLayout = categoryBlock.querySelector('[name$="[settings][layout]"]');
  ["grid", "compact", "cards", "carousel", "editorial_mosaic", "full_width_banners"].forEach((layout) => {
    categoryLayout.value = layout;
    categoryLayout.dispatchEvent(new window.Event("change", { bubbles: true }));
    assert.ok(categoryGrid().classList.contains(`is-${layout}`), `${layout} must render its own Category Grid preview structure.`);
  });
  const presentationCases = [
    ["margin_horizontal", "9", "marginLeft", "9px"],
    ["padding_vertical", "11", "paddingTop", "11px"],
    ["padding_horizontal", "7", "paddingLeft", "7px"],
    ["block_radius", "15", "borderRadius", "15px"],
  ];
  presentationCases.forEach(([fieldName, value, styleName, expected]) => {
    const field = categoryBlock.querySelector(`[name$="[settings][${fieldName}]"]`);
    field.value = value;
    field.dispatchEvent(new window.Event("input", { bubbles: true }));
    assert.equal(categoryFrame().style[styleName], expected, `${fieldName} must update the Home preview instantly.`);
  });
  const mergeUp = categoryBlock.querySelector('[name$="[settings][margin_top]"]');
  const mergeDown = categoryBlock.querySelector('[name$="[settings][margin_bottom]"]');
  mergeUp.value = "13";
  mergeUp.dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(categoryFrame().style.transform, "translateY(-13px)", "Merge up must pull the Home element toward the section above.");
  mergeDown.value = "17";
  mergeDown.dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(categoryFrame().style.transform, "translateY(4px)", "Merge down must pull the Home element toward the section below.");
  const backgroundField = categoryBlock.querySelector('[name$="[settings][block_background]"]');
  backgroundField.value = "#eaf6f2";
  backgroundField.dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(categoryFrame().style.backgroundColor, "rgb(234, 246, 242)", "Block background must update the Home preview instantly.");
  presentationCases.forEach(([fieldName]) => {
    const field = categoryBlock.querySelector(`[name$="[settings][${fieldName}]"]`);
    field.value = "0";
    field.dispatchEvent(new window.Event("input", { bubbles: true }));
  });
  mergeUp.value = "0";
  mergeDown.value = "0";
  assert.equal(categoryFrame().style.marginTop, "0px", "Zero space above must join adjacent sections without a separator.");
  assert.equal(categoryFrame().style.marginBottom, "0px", "Zero space below must join adjacent sections without a separator.");

  const firstBlock = window.document.querySelector(".mobishop-builder-block");
  click(window, firstBlock.querySelector(".mobishop-block-name"));
  assert.equal(firstBlock.classList.contains("is-collapsed"), true, "Clicking the card identity must not open the element editor.");
  assert.equal(window.document.getElementById("mobishop-home-builder").classList.contains("is-editing"), false, "The element list must remain visible after clicking the card identity.");
  click(window, firstBlock.querySelector(".mobishop-toggle-block-settings"));
  assert.equal(firstBlock.classList.contains("is-collapsed"), false, "The down arrow must open the element editor.");
  assert.equal(window.document.getElementById("mobishop-home-builder").classList.contains("is-editing"), true, "Opening with the arrow must switch the list into its dedicated editor view.");
  click(window, firstBlock.querySelector(".mobishop-toggle-block-settings"));
  assert.equal(firstBlock.classList.contains("is-collapsed"), true, "The up arrow must close the dedicated element editor.");
  assert.equal(window.document.getElementById("mobishop-home-builder").classList.contains("is-editing"), false, "Closing with the arrow must restore the complete element list.");

  click(window, window.document.querySelector('[data-mobishop-element-category="products"]'));
  assert.equal(window.document.querySelectorAll('#mobishop-element-picker .mobishop-element-group[data-element-category="products"]:not([hidden])').length, 1, "Products filter must keep product cards visible inside Add Elements.");
  assert.equal(window.document.querySelectorAll("#mobishop-element-picker .mobishop-element-group[hidden]").length, 1, "Products filter must hide other Add Elements categories.");
  assert.equal(window.document.querySelector('[data-mobishop-element-category="products"]').getAttribute("aria-pressed"), "true", "The selected Add Elements category must expose its active state.");
  window.document.getElementById("mobishop-element-picker-search").value = "Layout";
  window.document.getElementById("mobishop-element-picker-search").dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(window.document.querySelectorAll('#mobishop-element-picker .mobishop-element-group:not([hidden])').length, 0, "Search must stay constrained to the selected Add Elements category.");
  window.document.getElementById("mobishop-element-picker-search").value = "";
  window.document.getElementById("mobishop-element-picker-search").dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(window.document.querySelectorAll('#mobishop-element-picker .mobishop-element-group[data-element-category="products"]:not([hidden])').length, 1, "Clearing search must restore the selected category instead of every card.");
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block[hidden]").length, 0, "Add Elements filters must never hide elements already placed on the Home page.");
  click(window, window.document.querySelector('[data-mobishop-element-category="all"]'));
  assert.equal(window.document.querySelectorAll("#mobishop-element-picker .mobishop-element-group[hidden]").length, 0, "All must restore every Add Elements card.");

  click(window, window.document.getElementById("mobishop-expand-all"));
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block.is-collapsed").length, 0, "Expand All must open every element.");
  click(window, window.document.getElementById("mobishop-collapse-all"));
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block.is-collapsed").length, 18, "Collapse All must close every element.");

  click(window, firstBlock.querySelector(".mobishop-duplicate-block"));
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block").length, 19, "Duplicate must clone an element.");
  click(window, firstBlock.nextElementSibling.querySelector(".mobishop-delete-block"));
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block").length, 18, "Remove must delete the selected element.");

  const hero = window.document.querySelector('[data-type="hero_slider"]');
  click(window, hero.querySelector(".mobishop-add-hero-block-item"));
  assert.equal(hero.querySelectorAll(".mobishop-hero-block-item").length, 2, "Add Slide must add a real Hero item.");
  assert.match(hero.querySelectorAll(".mobishop-hero-block-item")[1].querySelector("input").name, /\[items\]\[1\]/, "New Hero fields must be reindexed.");
  click(window, hero.querySelectorAll(".mobishop-remove-hero-block-item")[1]);
  assert.equal(hero.querySelectorAll(".mobishop-hero-block-item").length, 1, "Remove Slide must remove only that slide.");

  const quickLinks = window.document.querySelector('[data-type="quick_links"]');
  click(window, quickLinks.querySelector(".mobishop-add-repeatable-item"));
  assert.equal(quickLinks.querySelectorAll(".mobishop-repeatable-item").length, 2, "Add Quick Link must add a real item.");
  assert.match(quickLinks.querySelectorAll(".mobishop-repeatable-item")[1].querySelector("input").name, /\[items\]\[1\]/, "New repeatable fields must be reindexed.");
  click(window, quickLinks.querySelectorAll(".mobishop-remove-repeatable-item")[1]);
  assert.equal(quickLinks.querySelectorAll(".mobishop-repeatable-item").length, 1, "Remove Quick Link must remove only that item.");

  const mediaCases = [
    ["app_header", ".mobishop-select-app-header-logo", ".mobishop-media-preview", ".mobishop-app-header-logo-url"],
    ["hero_slider", ".mobishop-select-hero-block-image", ".mobishop-hero-block-image-preview", ".mobishop-hero-block-image-url"],
    ["image_banner", ".mobishop-select-banner-image", ".mobishop-banner-image-preview", ".mobishop-banner-image-url"],
    ["coupon_banner", ".mobishop-select-media", ".mobishop-media-preview", ".mobishop-media-url"],
    ["video_banner", ".mobishop-select-media", ".mobishop-media-preview", ".mobishop-media-url"],
    ["quick_links", ".mobishop-select-media", ".mobishop-media-preview", ".mobishop-media-url"],
    ["banner_grid", ".mobishop-select-media", ".mobishop-media-preview", ".mobishop-media-url"],
  ];
  mediaCases.forEach(([type, buttonSelector, previewSelector, inputSelector]) => {
    const mediaBlock = window.document.querySelector(`[data-type="${type}"]`);
    const button = mediaBlock.querySelector(buttonSelector);
    const preview = mediaBlock.querySelector(previewSelector);
    const field = mediaBlock.querySelector(inputSelector);
    click(window, button);
    assert.match(field.value, /selected-\d+\.jpg$/, `${type} button must select an image from WordPress media.`);
    assert.equal(preview.src, field.value, `${type} button must update its settings preview.`);
    click(window, preview);
    assert.match(field.value, /selected-\d+\.jpg$/, `${type} preview must reopen WordPress media.`);
    assert.equal(preview.src, field.value, `${type} preview selection must update immediately.`);
  });
  assert.equal(mediaOpenCount, 14, "Every manual image button and preview must open WordPress media.");
  assert.match(window.document.querySelector(".mobishop-preview-coupon img").src, /selected-\d+\.jpg$/, "Media selection must update the mobile preview immediately.");

  const promoInput = window.document.querySelector(".promo-text");
  promoInput.value = "Live preview updated";
  promoInput.dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.match(window.document.querySelector(".mobishop-preview-promo").textContent, /Live preview updated/, "Input changes must update the Home preview instantly.");

  const appHeader = window.document.querySelector('[data-type="app_header"]');
  const cartToggle = appHeader.querySelector('[name$="[show_cart]"]');
  cartToggle.checked = false;
  cartToggle.dispatchEvent(new window.Event("change", { bubbles: true }));
  window.document.getElementById("mobishop-home-builder-form").dispatchEvent(new window.Event("submit", { bubbles: true, cancelable: true }));
  const saved = JSON.parse(Buffer.from(window.document.getElementById("mobishop-home-builder-payload").value, "base64").toString("utf8"));
  assert.equal(saved.find((block) => block.type === "app_header").settings.show_cart, "", "Unchecked settings must be saved as false.");
  actionType.value = "on_sale";
  actionType.dispatchEvent(new window.Event("change", { bubbles: true }));
  window.document.getElementById("mobishop-home-builder-form").dispatchEvent(new window.Event("submit", { bubbles: true, cancelable: true }));
  const savedAgain = JSON.parse(Buffer.from(window.document.getElementById("mobishop-home-builder-payload").value, "base64").toString("utf8"));
  const savedBanner = savedAgain.find((block) => block.type === "image_banner");
  assert.equal(savedBanner.settings.action_type, "collection", "The discounted-products action must save through the compatible collection route.");
  assert.equal(savedBanner.settings.action_value, "on_sale", "A second save must rebuild the payload with the latest action change.");

  const dragHandle = firstBlock.querySelector(".mobishop-builder-drag");
  dragHandle.dispatchEvent(new window.Event("pointerdown", { bubbles: true }));
  const dragStart = new window.Event("dragstart", { bubbles: true, cancelable: true });
  Object.defineProperty(dragStart, "dataTransfer", { value: { effectAllowed: "", setData() {} } });
  firstBlock.dispatchEvent(dragStart);
  const targetBlock = hero;
  targetBlock.getBoundingClientRect = () => ({ top: 0, height: 10 });
  const dragOver = new window.Event("dragover", { bubbles: true, cancelable: true });
  Object.defineProperty(dragOver, "clientY", { value: 9 });
  targetBlock.dispatchEvent(dragOver);
  firstBlock.dispatchEvent(new window.Event("dragend", { bubbles: true }));
  assert.equal(window.document.querySelector(".mobishop-builder-block").dataset.type, "hero_slider", "Drag and drop must reorder elements.");

  click(window, hero.querySelector(".mobishop-builder-block__header"));
  click(window, window.document.getElementById("mobishop-add-element"));
  assert.equal(window.document.getElementById("mobishop-element-picker").hidden, false, "Add Element must open the picker.");
  click(window, window.document.querySelector(".mobishop-create-element"));
  assert.equal(window.document.querySelectorAll(".mobishop-builder-block").length, 19, "Choosing an element must append its template immediately.");
  assert.equal(hero.nextElementSibling.dataset.type, "spacer", "Choosing an element must place it directly below the selected element.");
  assert.equal(hero.nextElementSibling.querySelector(".mobishop-block-name-input").value, "Spacer", "A directly added element must use its default label.");
  assert.equal(hero.nextElementSibling.classList.contains("is-collapsed"), true, "A directly added element must stay in the list until its arrow is pressed.");
  assert.equal(window.document.getElementById("mobishop-element-picker").hidden, true, "Direct addition must close Add Elements without another dialog.");

  console.log("Home Builder: all 18 previews and toolbar/editor interactions passed.");
}

function runMergeControlsContractTest() {
	const homePage = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "home-builder.php"), "utf8");
	const builderToolbar = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "builder-toolbar.php"), "utf8");
  const template = fs.readFileSync(path.join(pluginRoot, "admin", "templates", "block-template.php"), "utf8");
  const registry = fs.readFileSync(path.join(pluginRoot, "includes", "class-mobishop-block-registry.php"), "utf8");
  const pageStore = fs.readFileSync(path.join(pluginRoot, "includes", "class-mobishop-page-layout-store.php"), "utf8");
  const pageBuilder = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "page-builder.php"), "utf8");
	  const categoryBuilder = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "category-builder.php"), "utf8");
	  const chromeTemplate = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "fixed-chrome-card.php"), "utf8");
	  const cmsChromeSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "page_builder", "presentation", "widgets", "cms_page_chrome.dart"), "utf8");
  const heroBlockSource = fs.readFileSync(path.join(pluginRoot, "includes", "blocks", "class-mobishop-hero-slider-block.php"), "utf8");
  const bannerBlockSource = fs.readFileSync(path.join(pluginRoot, "includes", "blocks", "class-mobishop-banner-grid-block.php"), "utf8");
  const categoryGridBlockSource = fs.readFileSync(path.join(pluginRoot, "includes", "blocks", "class-mobishop-category-grid-block.php"), "utf8");
  const countdownBlockSource = fs.readFileSync(path.join(pluginRoot, "includes", "blocks", "class-mobishop-countdown-block.php"), "utf8");
  const homePreview = readAsset("home-builder.js");
  const pagePreview = fs.readFileSync(path.join(pluginRoot, "admin", "assets", "page-builder.js"), "utf8");
  const categoryPreview = fs.readFileSync(path.join(pluginRoot, "admin", "assets", "category-builder.js"), "utf8");
  const settingsSections = readAsset("settings-sections.js");
	const schemaMap = registry.match(/private const SCHEMA_FILES = array\(([\s\S]*?)\n\t\);/);
	assert.ok(schemaMap, "The Home registry schema map must remain discoverable by the coverage contract.");
	const homeTypes = Array.from(schemaMap[1].matchAll(/^\s*'([a-z_]+)'\s*=>\s*'[a-z-]+',?$/gm), function (match) { return match[1]; });

	assert.equal(homeTypes.length, 18, "The Section Layout contract must cover all 18 registered Home element types.");
	assert.equal((builderToolbar.match(/id="mobishop-add-element"/g) || []).length, 1, "Add Element must render exactly once in the shared toolbar.");
	const addElementIndex = homePage.indexOf("admin/pages/builder-toolbar.php");
	const renderedBlockIndex = homePage.indexOf("admin/templates/block-template.php");
	assert.ok(addElementIndex < renderedBlockIndex, "Add Element must remain in the original top toolbar.");
	assert.match(heroBlockSource, /mobishop-repeatable-item-actions[\s\S]*mobishop-remove-hero-block-item[\s\S]*mobishop-add-hero-block-item/, "Each Slide header must place Remove beside Add Slide.");
	assert.match(bannerBlockSource, /mobishop-repeatable-item-actions[\s\S]*mobishop-remove-repeatable-item[\s\S]*mobishop-add-repeatable-item/, "Each Banner header must place Remove beside Add Banner.");
	assert.doesNotMatch(heroBlockSource, /<p>\s*<button[\s\S]*mobishop-add-hero-block-item/, "Hero Slider must not keep a separate General Settings add control.");
	assert.doesNotMatch(bannerBlockSource, /<p><button[\s\S]*mobishop-add-repeatable-item/, "Banner Grid must not keep a separate General Settings add control.");
	assert.match(heroBlockSource, /mobishop-remove-hero-block-item[\s\S]*mobishop-add-hero-block-item[\s\S]*mobishop-slider-item-toggle[\s\S]*mobishop-toggle-state/, "Slide actions must render Remove, Add Slide and the shared On\/Off control together in that order.");
	assert.doesNotMatch(heroBlockSource, /mobishop-repeatable-item-toggle[\s\S]*Show/, "Slide cards must not keep the old Show checkbox label.");
	assert.match(heroBlockSource, /mobishop-repeatable-field--image-url[\s\S]*mobishop-repeatable-field--media[\s\S]*mobishop-repeatable-field--title[\s\S]*mobishop-repeatable-field--subtitle[\s\S]*mobishop-repeatable-field--button-label[\s\S]*mobishop-repeatable-field--button-position[\s\S]*mobishop-repeatable-field--action-type[\s\S]*mobishop-repeatable-field--action-value/, "Slide must preserve the in-app action type/value fields alongside button position.");
	assert.match(heroBlockSource, /\[action_type\][\s\S]*\[action_value\]/, "The displayed in-app action controls must submit both settings.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-slider-editor-item > \.mobishop-repeatable-field--action-value,[\s\S]*\.mobishop-slider-editor-item > \.mobishop-repeatable-field--action-type\s*\{\s*grid-row:\s*4;/, "Slide action fields must clear the protected header and text rows.");
	assert.match(readAsset("home-builder.css"), /:has\(> \.mobishop-repeatable-field--action-type\) > \.mobishop-repeatable-field--button-position\s*\{\s*grid-row:\s*5;/, "Slide position must not overlap its action selector.");
	assert.match(bannerBlockSource, /mobishop-repeatable-field--image-url[\s\S]*mobishop-repeatable-field--title[\s\S]*mobishop-repeatable-field--media[\s\S]*mobishop-repeatable-field--subtitle[\s\S]*mobishop-repeatable-field--button-label[\s\S]*mobishop-repeatable-field--action-value[\s\S]*mobishop-repeatable-field--action-type/, "Banner must expose every field used by the same fixed three-column card layout.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-slider-editor-item,[\s\S]*\.mobishop-banner-editor-item \.mobishop-builder-grid\s*\{[\s\S]*grid-template-columns:\s*repeat\(3/, "Slide and Banner cards must share the same three-column editor grid.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-repeatable-field--image-url\s*\{\s*grid-column:\s*1;\s*grid-row:\s*1;\s*\}[\s\S]*\.mobishop-repeatable-field--action-type\s*\{\s*grid-column:\s*2;\s*grid-row:\s*3;\s*\}/, "The two field columns must follow the approved row order.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-slider-editor-item\s*>\s*\.mobishop-hero-block-item__header\s*\{[^}]*grid-row:\s*1;[^}]*order:\s*-10;/, "The Slide header must stay in the first row above all card fields.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-slider-editor-item\s*>\s*\.mobishop-repeatable-field--button-link,[\s\S]*grid-row:\s*4;/, "Current Slider button fields must shift below the protected header row.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-repeatable-field--button-link\s*\{\s*grid-column:\s*1;\s*grid-row:\s*3;\s*\}[\s\S]*\.mobishop-repeatable-field--button-position\s*\{\s*grid-column:\s*2;\s*grid-row:\s*3;\s*\}/, "Button Link and Button Position must replace the old action fields without changing the approved grid.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-banner-editor-item \.mobishop-repeatable-field--media\s*\{[\s\S]*grid-column:\s*3;[\s\S]*grid-row:\s*1 \/ 4/, "The image picker and preview must stay in the third column.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-repeatable-item-actions \.mobishop-repeatable-add\s*\{[\s\S]*color:\s*#fff\s*!important/, "Add Banner and Add Slide labels must remain white.");
	assert.match(homePreview, /repeatableItem = action\.closest\("\.mobishop-banner-editor-item"\)[\s\S]*repeatableItem\.querySelector\("\.mobishop-media-url"\)/, "The Banner media picker must keep updating the URL after the image controls move to column three.");
	assert.match(heroBlockSource, /mobishop-slider-image-setting--aspect-ratio[\s\S]*mobishop-slider-image-setting--interval[\s\S]*mobishop-slider-image-setting--image-fit[\s\S]*mobishop-slider-image-setting--border-radius[\s\S]*mobishop-slider-image-setting--horizontal-padding[\s\S]*mobishop-slider-image-setting--text-color[\s\S]*mobishop-slider-image-setting--text-position[\s\S]*mobishop-slider-image-setting--overlay-strength[\s\S]*mobishop-slider-image-setting--indicator-position[\s\S]*mobishop-slider-image-setting--indicator-style[\s\S]*mobishop-slider-image-setting--auto-play[\s\S]*mobishop-slider-image-setting--show-indicators/, "Hero Slider Image Settings must follow the approved four-row order.");
	assert.match(settingsSections, /classList\.contains\("mobishop-slider-image-setting"\)\)\s*\{\s*return "image";/, "All reordered Hero Slider controls must stay together inside Image Settings.");
	assert.match(categoryGridBlockSource, /mobishop-category-grid-image-setting--title[\s\S]*mobishop-category-grid-image-setting--subtitle[\s\S]*mobishop-category-grid-image-setting--category-ids[\s\S]*mobishop-category-grid-image-setting--layout[\s\S]*mobishop-category-grid-image-setting--limit[\s\S]*mobishop-category-grid-image-setting--columns[\s\S]*mobishop-category-grid-image-setting--gap[\s\S]*mobishop-category-grid-image-setting--image-size[\s\S]*mobishop-category-grid-image-setting--image-shape[\s\S]*mobishop-category-grid-image-setting--label-color[\s\S]*mobishop-category-grid-image-setting--label-size[\s\S]*mobishop-category-grid-image-setting--hide-empty[\s\S]*mobishop-category-grid-image-setting--show-names/, "Category Grid Image Settings must follow the approved five-row order.");
	assert.doesNotMatch(categoryGridBlockSource, /Parent Category ID/, "Category Grid must not expose the removed Parent Category ID field.");
	assert.match(categoryGridBlockSource, /mobishop-category-grid-image-setting--hide-empty[\s\S]*mobishop-page-master-toggle[\s\S]*mobishop-toggle-state[\s\S]*mobishop-category-grid-image-setting--show-names[\s\S]*mobishop-page-master-toggle[\s\S]*mobishop-toggle-state/, "Category Grid visibility fields must use the shared On/Off switches in the final row.");
	assert.match(settingsSections, /classList\.contains\("mobishop-category-grid-image-setting"\)\)\s*\{\s*return "image";/, "Every reordered Category Grid control must remain inside Image Settings.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-category-grid-image-setting--hide-empty\s*\{\s*grid-column-start:\s*1;\s*\}[\s\S]*\.mobishop-category-grid-image-setting--show-names\s*\{\s*grid-column-start:\s*2;/, "The two Category Grid On/Off controls must start a dedicated final row.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-builder-field input\[type="text"\][\s\S]*width:\s*var\(--mobishop-field-width\)/, "Slide and Banner compaction must preserve the standard field width.");
	assert.doesNotMatch(chromeTemplate, /mobishop-footer-toggle-row/, "Footer toggles must use the original General Settings grid.");
  assert.match(template, /mobishop-builder-settings-content[\s\S]*Merge up[\s\S]*\[settings\]\[margin_top\][\s\S]*Merge down[\s\S]*\[settings\]\[margin_bottom\]/, "Every Home element must expose Merge up/down inside its shared settings section.");
  assert.match(template, /Space up[\s\S]*\[settings\]\[space_up\][\s\S]*Space down[\s\S]*\[settings\]\[space_down\]/, "Every Home element must expose the two independent section spacing controls.");
  assert.doesNotMatch(registry, /self::field\(\s*'margin_(?:top|bottom)'/, "Individual Home element schemas must not duplicate the shared merge controls.");
	assert.match(registry, /'margin_top'\s*=>\s*0,[\s\S]*'margin_bottom'\s*=>\s*0,[\s\S]*'space_up'\s*=>\s*0,[\s\S]*'space_down'\s*=>\s*0/, "The central Home registry must preserve defaults for all four numeric Section Layout values.");
  assert.match(pageStore, /self::field\( 'margin_top', __\( 'Merge up'/, "Every page element must expose Merge up through shared presentation fields.");
  assert.match(pageStore, /self::field\( 'margin_bottom', __\( 'Merge down'/, "Every page element must expose Merge down through shared presentation fields.");
  assert.match(pageStore, /self::field\( 'space_up', __\( 'Space up'/, "Every page element must expose Space up through shared presentation fields.");
  assert.match(pageStore, /self::field\( 'space_down', __\( 'Space down'/, "Every page element must expose Space down through shared presentation fields.");
  assert.match(pageBuilder, /partials\/page-builder-fields\.php/, "Page elements must use the shared Catalog field renderer.");
  const sharedPageFields = fs.readFileSync(path.join(pluginRoot, "admin", "partials", "page-builder-fields.php"), "utf8");
  assert.match(sharedPageFields, /return 'Section Layout Settings'/, "Page elements must group the five shared controls in Section Layout Settings.");
  assert.match(categoryBuilder, /Merge up[\s\S]*Merge down[\s\S]*Space up[\s\S]*Space down[\s\S]*element_background_color/, "Category must expose the same five Section Layout values.");
  assert.match(homePreview, /marginBottom - marginTop/, "Home preview must pull elements together instead of adding positive margins.");
  assert.match(pagePreview, /mergeDown-mergeUp/, "Page preview must pull elements together instead of adding positive margins.");
  assert.match(categoryPreview, /margin_bottom[^\n]+margin_top/, "Category preview must pull elements together instead of adding positive margins.");
	assert.match(settingsSections, /section_layout:\s*"Section Layout Settings"/, "Every element must use the same final Section Layout Settings heading.");
	assert.match(settingsSections, /sectionLayoutPanel\.className = "mobishop-section-layout-panel"[\s\S]*isolatedSectionLayoutHost\(container\)[\s\S]*sectionLayoutHost\.appendChild\(sectionLayoutPanel\)[\s\S]*sectionLayoutPanel\.appendChild\(finalHeading\)[\s\S]*sectionLayoutPanel\.appendChild\(buildSectionLayoutGrid/, "Section Layout Settings must always mount outside the settings wrapper as an independent final panel containing its own heading and grid.");
	assert.match(settingsSections, /function isolatedSectionLayoutHost\(container\)[\s\S]*closest\("\.mobishop-builder-block__body,\.mobishop-page-card__body"\) \|\| container/, "Every real element card must use its card body, rather than a preceding settings section, as the Section Layout host.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-section-layout-panel\s*\{[\s\S]*display:\s*block\s*!important;[\s\S]*grid-column:\s*1 \/ -1\s*!important;[\s\S]*padding:\s*14px\s*!important;[\s\S]*border:\s*1px solid #c9dfd9\s*!important;[\s\S]*border-radius:\s*10px\s*!important;[\s\S]*direction:\s*rtl\s*!important;/, "Section Layout Settings must be an independent bordered card matching General Settings rather than inheriting the previous section.");
	assert.match(pageStore, /'hide_on_scroll', __\( 'Hide while scrolling down'/, "The footer scrolling field must use the shorter approved title.");
	assert.doesNotMatch(pageStore, /Hide while scrolling down and show while scrolling up/, "The obsolete long scrolling field title must not return.");
	assert.match(readAsset("admin-theme.css"), /Every settings section starts with its first field on the physical right[\s\S]*\.mobishop-page-fields,[\s\S]*\.mobishop-builder-settings-content,[\s\S]*\.mobishop-product-icon-panel__body,[\s\S]*\.mobishop-category-general-fields,[\s\S]*direction:\s*rtl\s*!important;[\s\S]*text-align:\s*right\s*!important;/, "Every settings grid across all builders must start fields from the physical right.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-field\s*\{\s*align-items:flex-start;\s*\}[\s\S]*justify-self:start;/, "Page and Header/Footer fields must align their controls to the physical right in RTL.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-settings-section-title--section_layout\s*\{[\s\S]*background:\s*transparent\s*!important;[\s\S]*font-size:\s*20px\s*!important;/, "Every builder must render Section Layout as a real card heading like General Settings, not a strip borrowed from the previous section.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-settings-section-title--section_layout\s*\{[\s\S]*direction:\s*rtl\s*!important;[\s\S]*text-align:\s*right\s*!important;/, "Every Section Layout heading must remain physically aligned to the right.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-section-layout-grid\s*\{[\s\S]*grid-template-columns:\s*repeat\(3,\s*minmax\(150px,\s*1fr\)\);[\s\S]*padding:\s*14px 0 0;/, "Every independent Section Layout card must use the same three-column internal grid.");
	assert.match(readAsset("admin-theme.css"), /The five shared Section Layout controls must look identical in every Builder[\s\S]*\.mobishop-section-layout-column input\[type="number"\],[\s\S]*\.mobishop-section-layout-column input\[type="color"\][\s\S]*height:\s*var\(--mobishop-settings-control-height\)\s*!important;/, "Every Builder must use identical number and color control dimensions inside Section Layout Settings.");
	assert.match(readAsset("admin-theme.css"), /Category stores each shared setting in the label itself[\s\S]*\.mobishop-section-layout-column > label\s*\{[\s\S]*display:\s*flex\s*!important;[\s\S]*flex-direction:\s*column\s*!important;[\s\S]*align-items:\s*flex-start\s*!important;/, "Category Section Layout labels must use the same title-above-control structure as Home and page fields.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-section-layout-column--background \.mobishop-block-background-value\s*\{[\s\S]*opacity:\s*0\s*!important;[\s\S]*pointer-events:\s*none\s*!important;/, "Home must retain its submitted background value without showing a second Hex field that makes the shared component look different.");
	assert.doesNotMatch(categoryBuilder, /(?:margin_top|margin_bottom|space_up|space_down)[^>]*[\s\S]{0,180}?type="range"/, "Category Section Layout controls must no longer use sliders while every other Builder uses numbers.");
	assert.match(chromeTemplate, /mobishop-chrome-setting--section-layout mobishop-section-layout-panel[\s\S]*mobishop-settings-section-title mobishop-settings-section-title--section_layout[\s\S]*mobishop-section-layout-grid/, "Header and Footer must use the exact independent shared Section Layout panel, heading, and grid.");
	assert.match(categoryBuilder, /class="mobishop-page-card mobishop-category-element"[^>]*>[\s\S]*mobishop-category-element-expand[^>]*aria-expanded="false"[\s\S]*class="mobishop-page-card__body" hidden/, "The Category element card must load collapsed by default.");
	assert.ok(categoryBuilder.indexOf("Layout & Spacing") < categoryBuilder.indexOf("Categories & Subcategories"), "Category Layout & Spacing must remain above Categories & Subcategories.");
	assert.match(categoryBuilder, /Layout & Spacing[\s\S]*grid_columns[\s\S]*card_height[\s\S]*card_radius[\s\S]*card_width_percent[\s\S]*show_arrow[\s\S]*Colors & Appearance/, "Card height and Show arrow must use their requested positions inside Category Layout & Spacing.");
	assert.match(chromeTemplate, /mobishop-chrome-item-setting--header-cart/, "Only the Header Cart editor must receive the rebuilt Cart Settings layout.");
	assert.match(chromeTemplate, /mobishop-material-icon-choice[\s\S]*&#x/, "Header and Footer icon choices must use the bundled Material Icons font instead of unrelated WordPress Dashicons.");
	assert.match(readAsset("page-builder.css"), /@font-face\{font-family:"MobiShop Material Icons"[\s\S]*MaterialIcons-Regular\.otf/, "The HTML fallback preview must load the exact Material Icons font bundled with Flutter.");
	assert.doesNotMatch(homePage, /mobishop-preview__status/, "The Home preview must not render a fake operating-system status bar.");
	assert.doesNotMatch(homePage, /MobiShop Home Builder|Arrange the application home page/, "The unified CMS shell must replace the redundant Home page heading and description.");
	assert.doesNotMatch(homePage, /mobishop-preview__speaker/, "The Home phone frame must not render a decorative speaker.");
	assert.doesNotMatch(pageBuilder, /mobishop-page-phone__status/, "Page previews must not render a fake operating-system status bar.");
	assert.doesNotMatch(pageBuilder, /mobishop-page-builder__heading|mobishop-page-phone__speaker/, "Shared page builders must start directly with their workspace and use an even phone frame.");
	assert.doesNotMatch(categoryBuilder, /mobishop-category-phone__status/, "The Category preview must not render a fake operating-system status bar.");
	assert.doesNotMatch(categoryBuilder, /<h1>[\s\S]*Category Page Builder|Control the Category element once|mobishop-category-phone__speaker/, "Category must omit its redundant heading and decorative phone speaker.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-preview__device\s*\{[^}]*width:\s*304px;/, "The Home phone must use the smaller balanced preview width.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-preview__device\s*\{[^}]*border:\s*3px solid #2f806e;[^}]*background:\s*#2f806e;/, "The Home phone frame must use the MobiShop brand color.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-phone\s*\{[^}]*width:304px;[^}]*margin-inline:auto;/, "Every page phone must use the same smaller width and remain centered.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-phone\s*\{[^}]*border:3px solid #2f806e;[^}]*background:#2f806e;/, "Every page phone frame must use the MobiShop brand color.");
	assert.match(readAsset("category-builder.css"), /\.mobishop-category-phone\s*\{[^}]*width:304px;[^}]*margin-inline:auto;/, "The Category phone must use the same smaller width and remain centered.");
	assert.match(readAsset("category-builder.css"), /\.mobishop-category-phone\s*\{[^}]*border:3px solid #2f806e;[^}]*background:#2f806e;/, "The Category phone frame must use the MobiShop brand color.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-preview\s*\{[^}]*transform:none/, "Page phones must remain centered in their preview column.");
	assert.match(readAsset("category-builder.css"), /\.mobishop-category-mobile-preview\s*\{[^}]*transform:none/, "The Category phone must remain centered in its preview column.");
	assert.match(chromeTemplate, /class="mobishop-fixed-chrome-identity"/, "Fixed Header and Footer must expose a stable identity group for physical ordering.");
	assert.doesNotMatch(chromeTemplate, /Fixed position · arrange the visible items below/, "Header and Footer cards must omit the redundant helper copy.");
	const pageBuilderCss = readAsset("page-builder.css");
	const categoryBuilderCss = readAsset("category-builder.css");
	const flutterPreviewBridge = readAsset("flutter-preview-bridge.js");
	const homeBlockTemplate = fs.readFileSync(path.join(pluginRoot, "admin", "templates", "block-template.php"), "utf8");
	assert.match(pageBuilderCss, /\.mobishop-card-actions,[\s\S]*display:grid!important;[\s\S]*width:304px;[\s\S]*grid-template-columns:74px 74px 40px 104px;[\s\S]*gap:4px!important;[\s\S]*direction:ltr!important;/, "Every closed element card must use the same four action slots with fixed spacing and enough room for the complete On/Off label.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-preview__screen\s*\{[^}]*height:\s*640px;[^}]*touch-action:\s*pan-y;/, "Home preview must use the smaller mobile height while preserving touch scrolling.");
	assert.match(pageBuilderCss, /\.mobishop-page-phone__screen\s*\{[^}]*height:640px;[^}]*touch-action:pan-y;/, "Every page preview must use the same smaller mobile height while preserving scrolling.");
	assert.match(categoryBuilderCss, /\.mobishop-category-phone__screen\s*\{[^}]*height:640px;[^}]*touch-action:pan-y;/, "Category preview must use the same smaller mobile height while preserving scrolling.");
	assert.match(pageBuilderCss, /\.mobishop-flutter-preview\s*\{[^}]*width:360px;[^}]*height:800px;[^}]*touch-action:pan-y;[^}]*zoom:\.8;/, "Flutter must keep the canonical mobile viewport and scale the complete interactive screen without disabling scrolling.");
	assert.match(pageBuilder, /file_exists\( MOBISHOP_PATH \. 'admin\/flutter-preview\/index\.html' \)[\s\S]*id="mobishop-flutter-preview"[\s\S]*mobishop-legacy-preview-fallback/, "Page builders must use the embedded Flutter Web preview with the legacy preview retained only as a local fallback.");
	assert.match(flutterPreviewBridge, /fetch\(String\(config\.layoutPreviewEndpoint\)[\s\S]*body: JSON\.stringify\(\{ layout: serializeLayout\(\) \}\)[\s\S]*sendLayout\(layout\)/, "Unsaved fields must pass through the canonical server normalizer before Flutter renders them.");
	assert.match(flutterPreviewBridge, /controller\.abort\(\)[\s\S]*requestNumber[\s\S]*number === requestNumber/, "A newer field value must cancel and supersede an older preview request instead of appearing late.");
	assert.match(flutterPreviewBridge, /event\.source !== frame\.contentWindow[\s\S]*event\.origin !== frameOrigin/, "Flutter readiness messages must be accepted only from the embedded preview frame and its resolved origin.");
	assert.match(flutterPreviewBridge, /form\.elements[\s\S]*field\.name\.indexOf\("layout\["\)/, "The Flutter bridge must serialize the live form, including its current element order, before canonical normalization.");
	assert.match(pageBuilderCss, /\.mobishop-page-card__header > \.mobishop-card-actions,[\s\S]*\.mobishop-builder-block__header > \.mobishop-card-actions\s*\{\s*position:absolute;\s*top:50%;\s*left:12px;\s*margin:0;\s*transform:translateY\(-50%\);\s*\}/, "Every desktop closed-card action strip must share the same physical anchor instead of depending on RTL flex distribution.");
	assert.match(pageBuilderCss, /\.mobishop-card-action--primary\s*\{\s*grid-column:1;\s*grid-row:1;\s*\}[\s\S]*\.mobishop-card-action--secondary\s*\{\s*grid-column:2;\s*grid-row:1;\s*\}[\s\S]*\.mobishop-card-action--expand\s*\{\s*grid-column:3;\s*grid-row:1;\s*\}[\s\S]*\.mobishop-card-action--toggle\s*\{\s*grid-column:4;\s*grid-row:1;/, "Primary, secondary, expand, and On/Off controls must keep the same columns and the same single row.");
	assert.match(homeBlockTemplate, /mobishop-builder-block__actions mobishop-card-actions[\s\S]*mobishop-card-action--primary[\s\S]*mobishop-card-action--secondary[\s\S]*mobishop-card-action--expand[\s\S]*mobishop-card-action--toggle/, "All Home top-level elements must use the canonical Header and Footer action order.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-builder-block \.mobishop-builder-block__actions\.mobishop-card-actions\s*\{[^}]*display:\s*grid\s*!important;[^}]*direction:\s*ltr\s*!important;/, "Home-specific element rules must not override the canonical closed-card action slots.");
	assert.match(chromeTemplate, /class="mobishop-card-actions"[\s\S]*mobishop-card-action--primary[\s\S]*mobishop-card-action--secondary[\s\S]*mobishop-card-action--expand[\s\S]*mobishop-card-action--toggle/, "Header and Footer must use all four canonical closed-card action slots.");
	assert.match(pageBuilder, /class="mobishop-card-actions"[\s\S]*mobishop-card-action-placeholder mobishop-card-action--primary[\s\S]*mobishop-card-action-placeholder mobishop-card-action--secondary[\s\S]*mobishop-card-action--expand[\s\S]*mobishop-card-action--toggle/, "Catalog, Product, Wishlist, and Account elements must reserve the same four closed-card action slots.");
	assert.match(categoryBuilder, /class="mobishop-card-actions"[\s\S]*mobishop-card-action-placeholder mobishop-card-action--primary[\s\S]*mobishop-card-action-placeholder mobishop-card-action--secondary[\s\S]*mobishop-card-action--expand[\s\S]*mobishop-card-action--toggle/, "Category elements must reserve the same four closed-card action slots.");
	assert.match(pageBuilder, /mobishop-builder-switch mobishop-builder-switch--card mobishop-card-action mobishop-card-action--toggle[\s\S]*mobishop-builder-switch__track[\s\S]*mobishop-builder-switch__state/, "Every shared page element must use the exact Header and Footer card toggle component.");
	assert.match(categoryBuilder, /mobishop-builder-switch mobishop-builder-switch--card mobishop-card-action mobishop-card-action--toggle[\s\S]*mobishop-builder-switch__track[\s\S]*mobishop-builder-switch__state/, "Category must use the exact Header and Footer card toggle component.");
	assert.match(pageBuilderCss, /\.mobishop-page-builder :is\(\.mobishop-page-card,\.mobishop-fixed-chrome-card\),[\s\S]*border:1px solid #d8e5e1;[\s\S]*border-radius:10px;[\s\S]*background:#fff;/, "Every page, Home, Category, Header, and Footer card must share one exterior shell.");
	assert.doesNotMatch(pageBuilderCss, /\.mobishop-page-card__body[^,{]*\.mobishop-card-actions/, "The shared action layout must never target controls inside an open element body.");
	assert.doesNotMatch(readAsset("chrome-layout.css"), /\.mobishop-page-card__header \.mobishop-chrome-transfer-actions\s*\{[^}]*order:/, "No page-specific Header/Footer rule may override the canonical closed-card action slots.");
	assert.doesNotMatch(readAsset("chrome-layout.css"), /\.mobishop-fixed-chrome-card \.mobishop-card-actions\s*\{[^}]*margin-inline/, "Header and Footer must not shift the shared action strip away from the common physical left edge.");
	assert.doesNotMatch(readAsset("chrome-layout.css"), /\.mobishop-chrome-transfer-actions \.(?:button|dashicons)\s*\{/, "Header and Footer must not override the shared card button or icon dimensions.");
	assert.doesNotMatch(readAsset("chrome-layout.css"), /\.mobishop-fixed-chrome-toggle(?:\s|\.|\{|>)/, "Header and Footer must not keep a separate On/Off implementation outside the shared card component.");
	assert.match(pageBuilderCss, /\.mobishop-page-card__header > \.mobishop-card-actions,[\s\S]*left:12px;/, "Header, Footer, and element action groups must share the same physical anchor.");
	assert.match(pageBuilderCss, /\.mobishop-builder-block__actions\.mobishop-card-actions\s*\{[^}]*justify-content:start!important;/, "Home element grid tracks must align exactly like Header and Footer instead of shifting right.");
	assert.match(pageBuilderCss, /\.mobishop-card-actions \.button\.mobishop-card-action\s*\{[^}]*height:34px;[^}]*padding:0 6px;[^}]*border-radius:7px!important;[^}]*font-size:11px;/, "Every Header, Footer, and element card action button must share one compact size and shape.");
	assert.match(pageBuilderCss, /\.mobishop-card-actions \.mobishop-card-action--toggle\s*\{[^}]*width:104px;[^}]*height:34px;[^}]*gap:5px;[^}]*overflow:visible;[^}]*direction:ltr;/, "Every exterior card toggle must occupy the same unclipped slot with the label close to the switch.");
	assert.doesNotMatch(flutterPreviewBridge, /relayPreviewWheel|event\.preventDefault\(\)[\s\S]*mobishop-preview-scroll/, "Non-Home Flutter previews must retain their native wheel scrolling instead of sending events to the Home-only scroll bridge.");
	assert.doesNotMatch(builderToolbar, /<style\b/, "The shared toolbar must not inject page-specific CSS that overrides the common layout.");
	assert.doesNotMatch(homeBlockTemplate, /<style\b/, "Home element cards must rely on the common closed-card action grid.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-builder-status\s*\{\s*display:none!important\s*\}/, "Only the publication badge may stay hidden.");
	assert.doesNotMatch(readAsset("../templates/block-template.php"), /mobishop-builder-block__type/, "Element rows must not repeat the type below the element name.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-element-picker__content\s*\{[^}]*display:\s*grid;[^}]*grid-template-columns:\s*repeat\(2,\s*minmax\(0,\s*1fr\)\)/, "Add Element types must render as two large adjacent grid tiles.");
	assert.match(pageStore, /title_font_size[\s\S]*title_font_weight[\s\S]*title_alignment[\s\S]*title_max_width_percent[\s\S]*title_offset_x[\s\S]*title_offset_y/, "Header Title must expose typography, width, alignment, and position controls.");
	assert.match(readAsset("chrome-layout.js"), /title_font_size[\s\S]*title_font_weight[\s\S]*title_letter_spacing[\s\S]*positionStyle\(card,\s*item\)/, "The exact Header preview must apply every Title appearance and the shared position controls.");
	assert.match(chromeTemplate, /Quick header presets[\s\S]*'standard'[\s\S]*'search'[\s\S]*'centered'[\s\S]*'page'[\s\S]*'actions'[\s\S]*data-header-preset=/, "Header must expose five easy-to-scan preset choices.");
	assert.match(readAsset("chrome-layout.js"), /function headerPreset\(name\)[\s\S]*search_bar[\s\S]*centered[\s\S]*menu[\s\S]*page[\s\S]*title[\s\S]*actions[\s\S]*account/, "Header presets must cover search-first, centered-brand, page-title, and action-rich layouts.");
	for (const titleSetting of ["title_font_size", "title_font_weight", "title_alignment", "title_max_width_percent", "title_letter_spacing", "title_line_height", "title_transform"]) {
		assert.match(cmsChromeSource, new RegExp(titleSetting), `Flutter mobile headers must consume ${titleSetting}.`);
	}
	assert.match(cmsChromeSource, /\$\{prefix\}_offset_x[\s\S]*\$\{prefix\}_offset_y/, "Flutter mobile headers must apply the shared horizontal and vertical item positions to Title and every other Header item.");
	assert.match(settingsSections, /keys:\s*\["margin_top",\s*"margin_bottom"\]/, "Merge up and Merge down must share the first vertical column.");
	assert.match(settingsSections, /keys:\s*\["space_up",\s*"space_down"\]/, "Space up and Space down must share the second vertical column.");
	assert.match(settingsSections, /keys:\s*\["block_background",\s*"background_color",\s*"element_background_color"\]/, "The background control must use the final column across all Builder types.");
	assert.match(settingsSections, /\(\(value - min\) \/ \(max - min\)\) \* 100/, "Range progress must derive from the real min, max and value instead of a fixed visual fill.");
	assert.match(settingsSections, /element\.dataset\.element === "filter_bar"/, "Filter and Sort Bar must have an explicit compact section layout.");
	assert.match(settingsSections, /\^\(empty_state\|sign_in_state\)\$[\s\S]*title_size[\s\S]*show_description[\s\S]*button_action[\s\S]*show_button[\s\S]*section = "text"/, "Sign-in and Empty Wishlist message controls must stay together inside Text & Content.");
	assert.match(settingsSections, /filter_options:\s*"Available Filters"/, "Filter and Sort Bar must group its available filters together.");
	assert.match(settingsSections, /\^\(product_carousel\|product_grid\)\$[\s\S]*content_data[\s\S]*carousel_actions[\s\S]*card_layout[\s\S]*carousel_visibility[\s\S]*quick_add[\s\S]*carousel_wishlist/, "Product Carousel and Product Grid must share the explicit six-section settings map.");
	assert.match(settingsSections, /\^\(product_grid\|wishlist_grid\)\$[\s\S]*productType = pageElement\.dataset\.element/, "Catalog and Wishlist Product Grids must use the same specialized settings component as Home Product Grid.");
	const appRouterSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "app", "app_router.dart"), "utf8");
	const wishlistButtonSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "shared", "widgets", "product", "product_wishlist_button.dart"), "utf8");
	const wishlistScreenSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "wishlist", "presentation", "wishlist_screen.dart"), "utf8");
	const productScreenSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "product", "presentation", "product_detail_screen.dart"), "utf8");
	assert.match(productScreenSource, /CmsPageScaffold\([\s\S]*backgroundColor:\s*_cmsColor\([\s\S]*layout\.string\('page_background_color', '#FFFFFF'\)[\s\S]*Colors\.white/, "Product Page must use its CMS page background color with white as the safe default for every uncovered gap.");
	assert.match(pageStore, /private const VERSION = 25;/, "Page availability and the current builder controls must use the current layout schema.");
	assert.match(pageStore, /'settings'\s*=>\s*array\( 'page_background_color' => '#FFFFFF' \)/, "Every page layout must default its page background to white.");
	assert.match(pageStore, /saved_page_settings[\s\S]*page_background_color[\s\S]*sanitize_hex_color[\s\S]*#FFFFFF/, "Saved Product Page background colors must be sanitized and old layouts must stay white.");
	assert.match(pageStore, /submitted\['settings'\]\['page_background_color'\][\s\S]*#FFFFFF/, "Saving Product Page must preserve the new page-level background control.");
	assert.match(pageBuilder, /mobishop-page-settings-card[\s\S]*Page Settings[\s\S]*mobishop-page-card__header-color[\s\S]*Page background color[\s\S]*layout\[settings\]\[page_background_color\][\s\S]*#FFFFFF/, "Every shared Page Builder must expose its background color directly in the compact Page Settings card header.");
	assert.doesNotMatch(pageBuilder, /mobishop-product-page-settings[\s\S]*Colors & Appearance[\s\S]*Page background color/, "Page background color must not consume a separate Product Page section.");
	assert.match(pagePreview, /layout\[settings\]\[page_background_color\][\s\S]*mobishop-app-page[\s\S]*background:/, "The legacy Product preview must apply the page background independently from element backgrounds.");
	// PreviewEditRegion contributes no padding or layout changes; a spacing frame is still forbidden.
	assert.match(productScreenSource, /SliverToBoxAdapter\(\s*child:\s*(?:PreviewEditRegion\(\s*page:\s*'product',\s*target:\s*pageLayout\.element\('image_gallery'\)\.id,\s*child:\s*)?_ProductGallery\(/, "Product Gallery must start directly below the header without a spacing frame.");
	assert.match(productScreenSource, /_naturalAspectRatio[\s\S]*info\.image\.width[\s\S]*info\.image\.height[\s\S]*AnimatedSize/, "Product Gallery height must adapt to the loaded image dimensions.");
	assert.match(appRouterSource, /path:\s*'\/wishlist'[\s\S]*ref\.watch\(wishlistAccessProvider\)[\s\S]*WishlistScreen[\s\S]*requiresSignIn:\s*access\.requiresSignIn/, "Wishlist routing must use the shared CMS and platform access rule.");
	assert.match(wishlistButtonSource, /ref\.read\(wishlistAccessProvider\)[\s\S]*access\.requiresSignIn && !access\.signedIn[\s\S]*context\.push(?:<bool>)?\('\/auth'\)/, "Product Wishlist buttons must use the same access rule as the Wishlist page.");
	assert.match(wishlistScreenSource, /wishlist-sign-in-required[\s\S]*state: 'sign_in'[\s\S]*Sign in to view your wishlist[\s\S]*wishlist-sign-in-button/, "The signed-out Wishlist mode must render the dedicated in-page sign-in state.");
	assert.match(wishlistScreenSource, /component\.type\.endsWith\('_recommendations'\)[\s\S]*child: CatalogRecommendations\([\s\S]*settings: settings,/, "Wishlist must pass its recommendation settings to the shared catalog widget.");
	assert.match(recommendationSource, /'sign_in_recommendations'[\s\S]*widget\.settings\.string\('title', ''\)[\s\S]*'قد يعجبك أيضًا'[\s\S]*'You may also like'/, "The shared recommendation heading must retain both localized defaults.");
	assert.match(wishlistScreenSource, /final String action = settings\.string\([\s\S]*'button_action'[\s\S]*action == 'sign_in'[\s\S]*onSignIn[\s\S]*onContinueShopping/, "Wishlist message elements must execute exactly the selected Sign in or Continue shopping action.");
	assert.doesNotMatch(settingsSections, /element\.dataset\.element === "product_grid"[^\n]+section = "general"/, "Catalog Product Grid must not be forced back into its obsolete single General Settings bucket.");
	assert.match(settingsSections, /\^pagination_\|\^products_per_page\$[\s\S]*section = "pagination"/, "Catalog pagination must remain a dedicated section while reusing the Home Product Grid component.");
	assert.match(settingsSections, /querySelectorAll\(":scope > \.mobishop-builder-grid"\)[\s\S]*insertBefore\(field, grid\)[\s\S]*grid\.remove\(\)/, "Product settings must be flattened before sectioning so no field is hidden inside one generic bucket.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-hero-block-item__header\s*\{[\s\S]*direction:\s*rtl;[\s\S]*width:\s*100%;/, "Repeatable Slider and Banner headers must keep their title on the right.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-repeatable-item-actions\s*\{[\s\S]*justify-content:\s*flex-start;[\s\S]*direction:\s*ltr;[\s\S]*margin-inline-start:\s*auto;/, "Add, Remove, and On/Off controls must stay together on the left.");
	assert.doesNotMatch(readAsset("home-builder.css"), /\.mobishop-banner-editor-item > \.mobishop-hero-block-item__header/, "Banner header alignment must remain unchanged.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-slider-editor-item\.mobishop-hero-block-item \.mobishop-repeatable-field--media\s*\{[\s\S]*grid-row:\s*2 \/ 5;/, "Select Image and its preview must start below the Slider item header.");
	assert.match(readAsset("home-builder.css"), /:is\(\[data-type="product_carousel"\], \[data-type="product_grid"\]\) \.mobishop-builder-settings-content\s*\{[\s\S]*grid-template-columns:\s*repeat\(3,\s*minmax\(0,\s*1fr\)\);[\s\S]*direction:\s*rtl;/, "Product Carousel and Product Grid sections must use three equal RTL columns that fit inside the card.");
	assert.match(settingsSections, /container\.classList\.add\("mobishop-sectioned-settings-grid"\)/, "Regrouping settings must retain an explicit grid class after Section Layout moves outside the settings wrapper.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-builder-settings-content\.mobishop-sectioned-settings-grid\s*\{\s*display:grid;\s*grid-template-columns:repeat\(3,minmax\(0,1fr\)\);/, "Ordinary settings sections above Quick Add and Wishlist must remain a three-column grid.");
	assert.doesNotMatch(readAsset("home-builder.css"), /:is\(\[data-type="product_carousel"\], \[data-type="product_grid"\]\) \.mobishop-builder-settings-content\s*\{[^}]*minmax\(var\(--mobishop-field-width\)/, "Product sections must not use the field percentage as every column minimum because three columns would overflow the card.");
	assert.match(readAsset("home-builder.css"), /:is\(\[data-type="product_carousel"\], \[data-type="product_grid"\]\) \.mobishop-builder-settings-content > \.mobishop-builder-field--full\s*\{\s*grid-column:\s*auto;/, "Legacy full-width Product fields must join the same three-column section flow.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-product-icon-panel__body\s*\{[\s\S]*grid-template-columns:\s*repeat\(3,\s*minmax\(0,\s*1fr\)\);/, "Quick Add and Wishlist panels must use the same three-column grid.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-product-icon-panel__body > \.mobishop-builder-field\s*\{\s*grid-column:\s*auto;\s*grid-row:\s*auto;/, "Quick Add and Wishlist fields must auto-fill all three columns instead of reserving one and behaving like two columns.");
	assert.match(readAsset("home-builder.css"), /Quick Add\/Cart and Wishlist share the approved two-column fields \+ right position preview[\s\S]*\.mobishop-product-icon-field--quick_add_position,[\s\S]*\.mobishop-product-icon-field--product_wishlist_position\s*\{\s*grid-column:\s*1;\s*grid-row:\s*1 \/ 5;[\s\S]*quick_add_icon_variant,[\s\S]*product_wishlist_icon_variant\s*\{\s*grid-column:\s*3;\s*grid-row:\s*1;[\s\S]*quick_add_icon_style,[\s\S]*product_wishlist_icon_style\s*\{\s*grid-column:\s*2;\s*grid-row:\s*1;/, "Quick Add/Cart and Wishlist must use the approved right-side position preview with two ordered settings columns.");
	assert.match(readAsset("home-builder.css"), /quick_add_background_color,[\s\S]*product_wishlist_background_color\s*\{\s*grid-column:\s*3;\s*grid-row:\s*4;[\s\S]*quick_add_show_background,[\s\S]*product_wishlist_show_background\s*\{\s*grid-column:\s*2;\s*grid-row:\s*4;/, "Quick Add/Cart and Wishlist final rows must end with background color and background On/Off exactly like the approved mockup.");
	const productIconCss = readAsset("home-builder.css");
	const productIconCssStart = productIconCss.indexOf(".mobishop-product-icon-panel__body {");
	const productIconCssEnd = productIconCss.indexOf("@media (max-width: 782px)", productIconCssStart);
	assert.ok(productIconCssStart >= 0 && productIconCssEnd > productIconCssStart, "The product icon panel CSS must expose its desktop layout rules.");
	const productIconKeys = [
		"position", "icon_variant", "icon_style", "icon_size", "icon_color",
		"background_size", "radius", "background_color", "show_background"
	];
	const productIconMarkup = ["quick_add", "product_wishlist"].flatMap(function (prefix) {
		return productIconKeys.map(function (key) {
			const name = `${prefix}_${key}`;
			return `<div id="${name}" class="mobishop-builder-field mobishop-product-icon-field--${name}"></div>`;
		});
	}).join("");
	const productIconDom = new JSDOM(`<!doctype html><html><head><style>${productIconCss.slice(productIconCssStart, productIconCssEnd)}</style></head><body><section class="mobishop-product-icon-panel"><div class="mobishop-product-icon-panel__body">${productIconMarkup}</div></section></body></html>`);
	const approvedProductIconLayout = {
		position: ["1", "1 / 5"],
		icon_variant: ["3", "1"],
		icon_style: ["2", "1"],
		icon_size: ["3", "2"],
		icon_color: ["2", "2"],
		background_size: ["3", "3"],
		radius: ["2", "3"],
		background_color: ["3", "4"],
		show_background: ["2", "4"]
	};
	["quick_add", "product_wishlist"].forEach(function (prefix) {
		Object.entries(approvedProductIconLayout).forEach(function ([key, expected]) {
			const computed = productIconDom.window.getComputedStyle(productIconDom.window.document.getElementById(`${prefix}_${key}`));
			assert.deepEqual([computed.gridColumn, computed.gridRow], expected, `${prefix}_${key} must keep its approved computed position after the full CSS cascade.`);
		});
	});
	const ordinaryGridCssStart = productIconCss.indexOf(".mobishop-builder-settings-content.mobishop-sectioned-settings-grid {");
	const ordinaryGridCssEnd = productIconCss.indexOf(".mobishop-builder-background-control", ordinaryGridCssStart);
	const ordinaryGridDom = new JSDOM(`<!doctype html><html><head><style>${productIconCss.slice(ordinaryGridCssStart, ordinaryGridCssEnd)}</style></head><body><div id="ordinary-grid" class="mobishop-builder-settings-content mobishop-sectioned-settings-grid"><div id="ordinary-heading" class="mobishop-settings-section-title"></div><div class="mobishop-builder-field"></div><div class="mobishop-builder-field"></div><div class="mobishop-builder-field"></div><section id="ordinary-icon-panel" class="mobishop-product-icon-panel"></section></div></body></html>`);
	const ordinaryGridStyle = ordinaryGridDom.window.getComputedStyle(ordinaryGridDom.window.document.getElementById("ordinary-grid"));
	assert.equal(ordinaryGridStyle.display, "grid", "The browser must compute ordinary Product settings as a grid, not a one-column block flow.");
	assert.equal(ordinaryGridStyle.gridTemplateColumns, "repeat(3,minmax(0,1fr))", "The browser must compute three ordinary Product settings columns.");
	assert.equal(ordinaryGridDom.window.getComputedStyle(ordinaryGridDom.window.document.getElementById("ordinary-heading")).gridColumn, "1/-1", "Ordinary section headings must span the three fields without collapsing them.");
	assert.equal(ordinaryGridDom.window.getComputedStyle(ordinaryGridDom.window.document.getElementById("ordinary-icon-panel")).gridColumn, "1/-1", "Quick Add and Wishlist panels must span the grid without changing the fields above them.");
	assert.match(settingsSections, /function enhanceBooleanToggles\(root\)[\s\S]*mobishop-unified-boolean[\s\S]*mobishop-unified-boolean__state/, "All Builder boolean fields must be enhanced with the shared On/Off control.");
	assert.match(readAsset("admin-theme.css"), /Every boolean setting uses the same On\/Off control instead of a tick box[\s\S]*\.mobishop-unified-boolean__control > input\[type="checkbox"\][\s\S]*border-radius:\s*999px[\s\S]*content:\s*"Off"[\s\S]*content:\s*"On"/, "Every Builder must render boolean values as the shared On/Off switch rather than tick boxes.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-page-toggle\.mobishop-unified-boolean > span:not\(\.mobishop-unified-boolean__state\):not\(\.mobishop-unified-boolean__control\)/, "Footer boolean fields must keep the unified switch container visible so On/Off values cannot become empty boxes.");
	assert.doesNotMatch(readAsset("admin-theme.css"), /data-element="filter_sort"/, "The obsolete Filter and Sort selector must not return.");
	assert.match(pageStore, /'block_height'[^\n]+56/, "Filter and Sort Bar must use the compact 56px default height.");
	assert.match(pagePreview, /checked\(card, "show_result_count", false\)/, "Filter result count must default to hidden in both Flutter and the live preview.");
	assert.match(pagePreview, /filter_icon_offset_y", -2/, "Filter icon vertical position must reach the live preview.");
  assert.match(pageStore, /quick_add_icon_size[^\n]+array\(\), 10, 36/, "Quick Add icons must support compact sizes down to 10px.");
  assert.match(pageStore, /quick_add_background_size[^\n]+array\(\), 10, 64/, "Quick Add backgrounds must support compact sizes down to 10px.");
  assert.match(pageStore, /product_wishlist_icon_size[^\n]+array\(\), 10, 36/, "Wishlist icons must support compact sizes down to 10px.");
  assert.match(pageStore, /product_wishlist_background_size[^\n]+array\(\), 20, 64/, "Wishlist backgrounds must support compact sizes down to 20px.");

	function layoutField(name, label, extraClass = "") {
		return `<div class="mobishop-page-field ${extraClass}"><label>${label}</label><input name="layout[elements][0][settings][${name}]" value="0"></div>`;
	}
	const quickKeys = ["quick_add_enabled", "quick_add_icon_style", "quick_add_icon_variant", "quick_add_radius", "quick_add_icon_size", "quick_add_background_size", "quick_add_background_color", "quick_add_icon_color", "quick_add_show_background"];
	const quickMarkup = quickKeys.map(function (key) { return layoutField(key, key); }).join("") + layoutField("quick_add_position", "Quick add position");
	const catalogProductKeys = ["columns", "gap", "card_style", "card_radius", "image_ratio", "show_name", "show_price", "show_regular_price", "show_badge", "show_rating", "show_wishlist", "product_wishlist_icon_variant", "product_wishlist_icon_style", "product_wishlist_icon_size", "product_wishlist_icon_color", "product_wishlist_show_background", "product_wishlist_background_color", "product_wishlist_background_size", "product_wishlist_radius", "product_wishlist_position", "pagination_mode", "products_per_page", "pagination_label", "pagination_size"];
	const catalogProductMarkup = quickMarkup + catalogProductKeys.map(function (key) { return layoutField(key, key); }).join("");
	const sharedMarkup = layoutField("margin_top", "Merge up", "mobishop-section-layout-field") + layoutField("margin_bottom", "Merge down", "mobishop-section-layout-field") + layoutField("space_up", "Space up", "mobishop-section-layout-field") + layoutField("space_down", "Space down", "mobishop-section-layout-field") + layoutField("background_color", "Background", "mobishop-section-layout-field");
	const categoryShared = ["margin_top", "margin_bottom", "space_up", "space_down", "element_background_color"].map(function (key, index) { return `<label>${key}<input name="category_general[${key}]" value="${index + 1}"></label>`; }).join("");
	const categoryLayout = `<label>Layout<select name="category_general[category_layout]"><option>Default</option></select></label><label>Open categories<select name="category_general[navigation_mode]"><option>Same page</option></select></label><label>Grid columns<select name="category_general[grid_columns]"><option>2</option></select></label>`;
	const categoryAppearance = `<label>Image size<input name="category_general[image_size]" value="52"></label><label>Font size<input name="category_general[font_size]" value="14"></label><label>Card style<select name="category_general[card_style]"><option>Outlined</option></select></label>`;
	const nestedTitlePair = `<div class="mobishop-repeatable-item"><div class="mobishop-builder-field"><input name="blocks[0][settings][items][0][title]"></div><div class="mobishop-builder-field"><input name="blocks[0][settings][items][0][subtitle]"></div></div>`;
	const carouselKeys = ["title", "subtitle", "source", "limit", "category_id", "product_ids", "show_view_all", "view_all_label", "action_type", "action_value", "card_style", "item_width", "image_ratio", "card_radius", "show_name", "show_price", "show_regular_price", "show_badge", "show_rating", "quick_add_enabled", "quick_add_icon_size", "show_wishlist", "product_wishlist_icon_size"];
	const productGridKeys = carouselKeys.filter(function (key) { return key !== "item_width"; }).concat("columns");
	const carouselMarkup = `<div class="mobishop-builder-grid">${carouselKeys.map(function (key) { return `<div class="mobishop-builder-field"><label>${key}</label><input name="blocks[0][settings][${key}]" value="0"></div>`; }).join("")}</div>` + sharedMarkup.replaceAll("layout[elements][0]", "blocks[0]");
	const productGridMarkup = `<div class="mobishop-builder-grid">${productGridKeys.map(function (key) { return `<div class="mobishop-builder-field"><label>${key}</label><input name="blocks[1][settings][${key}]" value="0"></div>`; }).join("")}</div>` + sharedMarkup.replaceAll("layout[elements][0]", "blocks[1]");
	const sectionDom = new JSDOM(`<!doctype html><html><body><div class="mobishop-page-builder"><section data-element="product_grid"><div id="product-fields" class="mobishop-page-fields">${catalogProductMarkup}${sharedMarkup}<div class="mobishop-page-field"><label id="page-boolean"><input type="checkbox" name="layout[elements][0][settings][catalog_extra_toggle]" checked> Extra</label></div></div></section></div><div class="mobishop-builder-wrap"><section data-type="product_carousel"><div id="carousel-fields" class="mobishop-builder-settings-content">${carouselMarkup}<div class="mobishop-builder-field"><label id="home-boolean"><input type="checkbox" name="blocks[0][settings][show_price]"> Show price</label></div></div></section><section data-type="product_grid"><div id="home-grid-fields" class="mobishop-builder-settings-content">${productGridMarkup}</div></section><div class="mobishop-builder-settings-content">${nestedTitlePair}</div></div><div class="mobishop-category-builder"><div id="category-fields" class="mobishop-category-general-fields">${categoryLayout}${categoryAppearance}${categoryShared}<label id="category-boolean"><input type="checkbox" name="category_general[show_arrow]"> Show arrow</label><label id="master-boolean" class="mobishop-page-master-toggle"><input type="checkbox" name="category_element_enabled"><span class="mobishop-toggle-state"></span></label></div></div></body></html>`, { runScripts: "outside-only" });
	sectionDom.window.eval(settingsSections);
	sectionDom.window.document.dispatchEvent(new sectionDom.window.Event("DOMContentLoaded"));
	const emptyDom = new JSDOM(`<!doctype html><html><body><div class="mobishop-page-builder"><section data-element="empty_state"><div id="empty-fields" class="mobishop-page-fields"><div class="mobishop-page-field"><label>Title<input name="layout[elements][2][settings][title]"></label></div><div class="mobishop-page-field"><label>Description<input name="layout[elements][2][settings][description]"></label></div><div class="mobishop-page-field"><label>Button label<input name="layout[elements][2][settings][button_label]"></label></div><div class="mobishop-page-field"><label>Button action<select name="layout[elements][2][settings][button_action]"><option value="shopping">Continue shopping</option><option value="sign_in">Sign in</option></select></label></div><div class="mobishop-page-field"><label>Show button<input type="checkbox" name="layout[elements][2][settings][show_button]" checked></label></div></div></section></div></body></html>`, { runScripts: "outside-only" });
	emptyDom.window.eval(settingsSections);
	emptyDom.window.document.dispatchEvent(new emptyDom.window.Event("DOMContentLoaded"));
	assert.deepEqual(Array.from(emptyDom.window.document.querySelectorAll("#empty-fields > .mobishop-settings-section-title"), function (heading) { return heading.textContent; }), ["Text & Content"], "Empty Wishlist must not render a separate Visibility & Display section.");
	assert.equal(emptyDom.window.document.querySelectorAll("#empty-fields > .mobishop-page-field").length, 5, "Empty Wishlist must preserve Title, Description, Button label, Button action, and Show button exactly once.");
	assert.equal(emptyDom.window.document.querySelectorAll('#empty-fields > .mobishop-page-field input[name$="[show_button]"]').length, 1, "Show button must remain available inside the Empty Wishlist content controls.");
	function sectionFieldCount(container) {
		const panel = container.querySelector(":scope > .mobishop-section-layout-panel");
		assert.ok(panel, "Every tested element must isolate Section Layout Settings in its own panel.");
		const heading = panel.querySelector(":scope > .mobishop-settings-section-title--section_layout");
		assert.ok(heading, "Every tested element must render Section Layout Settings.");
		const grid = heading.nextElementSibling;
		assert.ok(grid && grid.classList.contains("mobishop-section-layout-grid"), "Every Section Layout heading must be followed by the shared three-column grid.");
		return grid.querySelectorAll(":scope > .mobishop-section-layout-column > .mobishop-page-field, :scope > .mobishop-section-layout-column > .mobishop-builder-field, :scope > .mobishop-section-layout-column > label").length;
	}
	assert.equal(sectionFieldCount(sectionDom.window.document.getElementById("product-fields")), 5, "Product Grid must render exactly five fields in Section Layout Settings.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#product-fields .mobishop-settings-section-title"), function (heading) { return heading.childNodes[0].textContent; }), ["Card Layout", "Visibility & Display", "Quick Add", "Wishlist", "Layout & Spacing", "Pagination", "Section Layout Settings"], "Catalog Product Grid must reuse the Home Product Grid sections while keeping only its Catalog-specific Pagination and unmatched fields separate.");
	assert.equal(sectionDom.window.document.querySelectorAll("#product-fields > .mobishop-product-icon-panel").length, 2, "Catalog Product Grid must reuse the complete Home Quick Add and Wishlist panels.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#product-fields > .mobishop-product-icon-panel"), function (panel) { return panel.classList.contains("mobishop-product-icon-panel--quick_add") ? "quick_add" : "wishlist"; }), ["quick_add", "wishlist"], "Catalog Product Grid must place full Quick Add then full Wishlist directly below Visibility & Display.");
	const catalogPanelStyleDom = new JSDOM(`<!doctype html><html><head><style>${readAsset("page-builder.css")}\n${readAsset("admin-theme.css")}</style></head><body><div class="mobishop-page-builder"><section data-element="product_grid"><div id="catalog-fields-grid" class="mobishop-page-fields"><div class="mobishop-page-field"></div><div class="mobishop-page-field"></div><div class="mobishop-page-field"></div><section id="catalog-quick-add-panel" class="mobishop-product-icon-panel"><div id="catalog-icon-body" class="mobishop-product-icon-panel__body"><div id="catalog-position" class="mobishop-page-field mobishop-product-icon-field mobishop-product-icon-field--quick_add_position"></div><div id="catalog-variant" class="mobishop-page-field mobishop-product-icon-field mobishop-product-icon-field--quick_add_icon_variant"></div><div id="catalog-style" class="mobishop-page-field mobishop-product-icon-field mobishop-product-icon-field--quick_add_icon_style"></div><div id="catalog-background-color" class="mobishop-page-field mobishop-product-icon-field mobishop-product-icon-field--quick_add_background_color"></div><div id="catalog-show-background" class="mobishop-page-field mobishop-product-icon-field mobishop-product-icon-field--quick_add_show_background"></div></div></section></div></section></div></body></html>`);
	assert.equal(catalogPanelStyleDom.window.getComputedStyle(catalogPanelStyleDom.window.document.getElementById("catalog-quick-add-panel")).gridColumn, "1 / -1", "The browser must compute each Catalog Quick Add/Wishlist panel across the complete three-column card width.");
	assert.equal(catalogPanelStyleDom.window.getComputedStyle(catalogPanelStyleDom.window.document.getElementById("catalog-fields-grid")).gridTemplateColumns, "repeat(3,minmax(0,1fr))", "Catalog sections above Quick Add and Wishlist must remain an untouched three-column grid.");
	assert.equal(catalogPanelStyleDom.window.getComputedStyle(catalogPanelStyleDom.window.document.getElementById("catalog-icon-body")).gridTemplateColumns, "repeat(3, minmax(0, 1fr))", "Catalog Quick Add and Wishlist must compute the same internal three-column grid as Home.");
	assert.deepEqual(["catalog-position", "catalog-variant", "catalog-style", "catalog-background-color", "catalog-show-background"].map(function (id) { const style = catalogPanelStyleDom.window.getComputedStyle(catalogPanelStyleDom.window.document.getElementById(id)); return [style.gridColumn, style.gridRow]; }), [["1", "1 / 5"], ["3", "1"], ["2", "1"], ["3", "4"], ["2", "4"]], "Catalog Product Grid icon fields must compute the exact same approved positions as Home without affecting earlier sections.");
	assert.equal(sectionFieldCount(sectionDom.window.document.getElementById("category-fields")), 5, "Category must render exactly five fields in Section Layout Settings.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#category-fields > .mobishop-settings-section-title"), function (heading) { return heading.textContent; }), ["Image Settings", "Text & Content", "Colors & Appearance", "Layout & Spacing"], "Category must merge its basic controls into Layout & Spacing and place that section last, directly above Categories & Subcategories.");
	assert.equal(sectionDom.window.document.querySelectorAll('#category-fields > label:not(.mobishop-page-master-toggle)').length, 7, "Category regrouping must preserve every tested field exactly once.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#carousel-fields .mobishop-settings-section-title"), function (heading) { return heading.childNodes[0].textContent; }), ["Content & Data", "Actions & Navigation", "Card Layout", "Visibility & Display", "Quick Add", "Wishlist", "Section Layout Settings"], "Product Carousel must render the rebuilt sections in the approved order.");
	assert.equal(sectionFieldCount(sectionDom.window.document.getElementById("carousel-fields")), 5, "Product Carousel must preserve all five shared Section Layout controls after regrouping.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#home-grid-fields .mobishop-settings-section-title"), function (heading) { return heading.childNodes[0].textContent; }), ["Text & Content", "Content & Data", "Actions & Navigation", "Card Layout", "Visibility & Display", "Quick Add", "Wishlist", "Section Layout Settings"], "Home Product Grid must put Text & Content first while preserving the remaining requested sections.");
	assert.equal(sectionDom.window.document.querySelector("#home-grid-fields > .mobishop-settings-section-title").textContent, "Text & Content", "Home Product Grid opens with text controls without changing Catalog or Carousel ordering.");
	assert.equal(sectionDom.window.document.querySelectorAll("#carousel-fields .mobishop-home-product-visibility-row, #product-fields .mobishop-home-product-visibility-row").length, 0, "Product Carousel and Catalog retain their existing visibility layout.");
	assert.equal(sectionFieldCount(sectionDom.window.document.getElementById("home-grid-fields")), 5, "Product Grid must preserve all five shared Section Layout controls after regrouping.");
	assert.equal(sectionDom.window.document.querySelectorAll("#carousel-fields > .mobishop-builder-grid, #home-grid-fields > .mobishop-builder-grid").length, 0, "Product fields must not remain trapped in their original unsectioned grid.");
	assert.equal(sectionDom.window.document.querySelectorAll("#carousel-fields input[name]").length, carouselKeys.length + 6, "Product Carousel must preserve every setting exactly once, including the boolean fixture.");
	assert.equal(sectionDom.window.document.querySelectorAll("#home-grid-fields input[name]").length, productGridKeys.length + 5, "Product Grid must preserve every setting exactly once.");
	assert.equal(sectionDom.window.document.querySelectorAll("#carousel-fields > .mobishop-product-icon-panel").length, 2, "Product Carousel must render Quick Add and Wishlist as complete panels.");
	assert.equal(sectionDom.window.document.querySelectorAll("#home-grid-fields > .mobishop-product-icon-panel").length, 2, "Product Grid must render Quick Add and Wishlist as complete panels.");
	assert.equal(sectionDom.window.document.querySelectorAll("#carousel-fields.mobishop-sectioned-settings-grid, #home-grid-fields.mobishop-sectioned-settings-grid").length, 2, "Both Product builders must keep their ordinary settings grids after the icon panels are rebuilt.");
	assert.equal(sectionDom.window.document.querySelectorAll("#carousel-fields .mobishop-product-icon-panel > .mobishop-settings-section-title .mobishop-product-icon-field").length, 2, "Each Product Carousel icon panel must keep its enable switch in the section header.");
	assert.equal(sectionDom.window.document.querySelectorAll("#home-grid-fields .mobishop-product-icon-panel > .mobishop-settings-section-title .mobishop-product-icon-field").length, 2, "Each Product Grid icon panel must keep its enable switch in the section header.");
	assert.equal(sectionDom.window.document.querySelectorAll(".mobishop-product-icon-panel .mobishop-section-layout-panel").length, 0, "No previous Product section may absorb the independent Section Layout panel.");
	assert.equal(sectionDom.window.document.querySelectorAll("#page-boolean.mobishop-unified-boolean, #home-boolean.mobishop-unified-boolean, #category-boolean.mobishop-unified-boolean").length, 3, "Page, Home, and Category boolean fields must all receive the shared On/Off control.");
	assert.equal(sectionDom.window.document.querySelectorAll(".mobishop-unified-boolean__state").length, 3, "Each enhanced boolean must receive exactly one On/Off state label.");
	assert.equal(sectionDom.window.document.querySelectorAll(".mobishop-unified-boolean__control > input[type=checkbox] + .mobishop-unified-boolean__state").length, 3, "On/Off text must stay beside its switch inside one control instead of being separated by the field title.");
	assert.equal(sectionDom.window.document.querySelectorAll("#master-boolean.mobishop-unified-boolean").length, 0, "Existing card-level On/Off controls must not be wrapped or visually changed twice.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#product-fields > .mobishop-section-layout-panel > .mobishop-section-layout-grid > .mobishop-section-layout-column"), function (column) { return Array.from(column.querySelectorAll("input[name]"), function (input) { return input.name.match(/\[([^\]]+)\]$/)[1]; }); }), [["margin_top", "margin_bottom"], ["space_up", "space_down"], ["background_color"]], "Page elements must render Merge, Space, and Background in the requested columns.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#category-fields > .mobishop-section-layout-panel > .mobishop-section-layout-grid > .mobishop-section-layout-column"), function (column) { return Array.from(column.querySelectorAll("input[name]"), function (input) { return input.name.match(/\[([^\]]+)\]$/)[1]; }); }), [["margin_top", "margin_bottom"], ["space_up", "space_down"], ["element_background_color"]], "Category must use the same requested column order.");
	assert.deepEqual(Array.from(sectionDom.window.document.querySelectorAll("#category-fields > .mobishop-section-layout-panel input[name]"), function (input) { return input.value; }).sort(), ["1", "2", "3", "4", "5"], "Category Section Layout must preserve every saved field value while moving the fields into the independent panel.");
	const categoryLayoutStyleDom = new JSDOM(`<!doctype html><html><head><style>${readAsset("admin-theme.css")}</style></head><body><div class="mobishop-category-builder"><div class="mobishop-section-layout-column"><label id="category-layout-label">Merge up<input type="number" value="7"></label></div></div></body></html>`);
	const categoryLayoutLabelStyle = categoryLayoutStyleDom.window.getComputedStyle(categoryLayoutStyleDom.window.document.getElementById("category-layout-label"));
	assert.deepEqual([categoryLayoutLabelStyle.display, categoryLayoutLabelStyle.flexDirection, categoryLayoutLabelStyle.alignItems, categoryLayoutLabelStyle.textAlign, categoryLayoutLabelStyle.direction], ["flex", "column", "flex-start", "right", "rtl"], "The browser must compute Category Section Layout labels with their title above the control and aligned from the right.");
	assert.equal(sectionDom.window.document.querySelectorAll(".mobishop-quick-add-row").length, 0, "Quick Add must use the original settings grid without injected rows.");
	assert.equal(sectionDom.window.document.querySelectorAll(".mobishop-title-subtitle-row").length, 0, "Title and Subtitle fields must use the original settings grid.");

	const isolatedLayoutMarkup = ["margin_top", "margin_bottom", "space_up", "space_down", "background_color"].map(function (key) {
		return `<div class="mobishop-page-field mobishop-section-layout-field"><label>${key}</label><input name="layout[elements][0][settings][${key}]" value="0"></div>`;
	}).join("");
	const isolatedLayoutDom = new JSDOM(`<!doctype html><html><body><div class="mobishop-page-builder"><section class="mobishop-page-card" data-element="product_grid"><div id="isolated-card-body" class="mobishop-page-card__body"><section id="previous-settings-section" class="previous-settings-section"><div id="isolated-fields" class="mobishop-page-fields"><div class="mobishop-page-field"><label>Grid columns</label><select name="layout[elements][0][settings][columns]"><option>2</option></select></div>${isolatedLayoutMarkup}</div></section></div></section></div></body></html>`, { runScripts: "outside-only" });
	isolatedLayoutDom.window.eval(settingsSections);
	isolatedLayoutDom.window.document.dispatchEvent(new isolatedLayoutDom.window.Event("DOMContentLoaded"));
	const isolatedCardBody = isolatedLayoutDom.window.document.getElementById("isolated-card-body");
	const isolatedPanel = isolatedCardBody.querySelector(":scope > .mobishop-section-layout-panel");
	assert.ok(isolatedPanel, "Section Layout Settings must be a direct child of the element card body.");
	assert.equal(isolatedLayoutDom.window.document.querySelectorAll("#previous-settings-section .mobishop-section-layout-panel").length, 0, "Section Layout Settings must never remain nested inside the preceding settings section.");
	assert.equal(isolatedPanel.querySelectorAll(":scope > .mobishop-section-layout-grid input[name]").length, 5, "Moving Section Layout outside the settings wrapper must preserve its five submitted values exactly once.");

	const promoBlock = fs.readFileSync(path.join(pluginRoot, "includes", "blocks", "class-mobishop-promo-strip-block.php"), "utf8");
	const homeBuilderCss = readAsset("home-builder.css");
	const homeScript = readAsset("home-builder.js");
	const flutterHomePreviewBridge = readAsset("flutter-home-preview-bridge.js");
	const pageScript = readAsset("page-builder.js");
	const liveEndpoint = fs.readFileSync(path.join(pluginRoot, "api", "class-home-layout-endpoint.php"), "utf8");
	const adminSource = fs.readFileSync(path.join(pluginRoot, "admin", "class-mobishop-admin.php"), "utf8");
	assert.match(homeBuilderCss, /\.mobishop-builder-switch input\[type="checkbox"\]\s*\{[\s\S]*clip-path:\s*inset\(50%\);[\s\S]*appearance:\s*none\s*!important;/, "Home switches must fully hide the native WordPress checkbox without changing their saved values.");
	assert.match(homeBuilderCss, /\.mobishop-builder-switch input\[type="checkbox"\]::before,[\s\S]*::after\s*\{[\s\S]*content:\s*none\s*!important;/, "Native WordPress checkbox marks must never leak behind the custom On/Off switch.");
	assert.match(settingsSections, /classList\.contains\("mobishop-promo-action-setting"\)\)\s*\{\s*return "actions";/, "All Promo Strip controls must stay together under Actions & Navigation.");
	assert.match(promoBlock, /mobishop-promo-action-setting--text[\s\S]*mobishop-promo-action-setting--background[\s\S]*mobishop-promo-action-setting--text-color[\s\S]*mobishop-promo-action-setting--action-type[\s\S]*mobishop-promo-action-setting--action-value/, "Promo Strip must expose the complete approved Actions & Navigation field set.");
	assert.match(homeBuilderCss, /mobishop-promo-action-setting--text\s*\{\s*grid-column:\s*1;[\s\S]*mobishop-promo-action-setting--background\s*\{\s*grid-column:\s*2;[\s\S]*mobishop-promo-action-setting--text-color\s*\{\s*grid-column:\s*3;[\s\S]*mobishop-promo-action-setting--action-type\s*\{\s*grid-column:\s*1;[\s\S]*mobishop-promo-action-setting--action-value\s*\{\s*grid-column:\s*2;/, "Actions & Navigation must follow the approved two-row map starting with Text on the right.");
	const checkoutSuggestions = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "checkout-suggestions.php"), "utf8");
	const checkoutFieldStore = fs.readFileSync(path.join(pluginRoot, "includes", "class-mobishop-checkout-fields-store.php"), "utf8");
	const checkoutEndpoint = fs.readFileSync(path.join(pluginRoot, "api", "class-checkout-config-endpoint.php"), "utf8");
	const checkoutFieldBuilder = fs.readFileSync(path.join(pluginRoot, "admin", "assets", "checkout-fields-builder.js"), "utf8");
	assert.match(checkoutSuggestions, /Restore Defaults[\s\S]*data-checkout-fields-list[\s\S]*data-checkout-field-template/, "Checkout must expose live defaults, ordered field cards and an add-field template.");
	assert.match(checkoutSuggestions, /data-checkout-add-field/, "Checkout fields must be addable.");
	assert.match(checkoutSuggestions, /mobishop-checkout-field-remove/, "Checkout fields must be removable.");
	assert.match(checkoutSuggestions, /draggable="true"/, "Checkout fields must be draggable.");
	assert.match(checkoutFieldStore, /get_checkout_fields\(\s*\$group\s*\)[\s\S]*OPTION[\s\S]*checkout_groups/, "Default Fields must snapshot WooCommerce's filtered runtime schema for the mobile checkout API.");
	assert.match(checkoutEndpoint, /MobiShop_Checkout_Fields_Store[\s\S]*checkout_groups/, "The checkout API must serve the saved field-builder schema.");
	assert.match(checkoutFieldStore, /DESIGN_OPTION[\s\S]*classic[\s\S]*summary_first[\s\S]*compact[\s\S]*save_design/, "Checkout must persist exactly the three supported real layouts.");
	assert.match(checkoutEndpoint, /'design'\s*=>\s*\$checkout_store->design\(\)/, "The checkout API must send the selected design to the native app.");
	assert.match(checkoutFieldBuilder, /function reindex/, "The checkout field editor must keep submitted indexes stable.");
	assert.match(checkoutFieldBuilder, /dragstart[\s\S]*dragover/, "The checkout field editor must reorder cards.");
	assert.match(checkoutFieldBuilder, /data-checkout-add-field/, "The checkout field editor must bind the add-field action.");
	assert.equal((checkoutSuggestions.match(/name="checkout_design"/g) || []).length, 1, "Checkout must render one three-choice design selector.");
	assert.match(checkoutSuggestions, /MobiShop_Checkout_Fields_Store::designs\(\)[\s\S]*name="checkout_design"[\s\S]*mobishop-checkout-design-option__preview/, "Every supported checkout design must render as a selectable visual layout card.");
	assert.doesNotMatch(checkoutSuggestions, /Suggested Products|suggestions\[/, "Suggested Products must be completely removed from the Checkout builder.");
	assert.doesNotMatch(checkoutEndpoint, /'suggestions'\s*=>|get_suggestions|wc_get_products/, "Checkout API must not query or return suggested products.");
	assert.doesNotMatch(settingsSections, /suggested_products|mobishop-checkout-suggestions-fields/, "Removed checkout suggestions must not retain runtime settings grouping.");
	const splashScreen = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "splash-screen.php"), "utf8");
	assert.equal((splashScreen.match(/class="mobishop-settings-section-title(?:\s[^\"]*)?"/g) || []).length, 2, "Splash Screen must contain exactly two settings sections.");
	["image_url", "image_width", "image_height", "image_fit", "image_shape", "store_name", "show_store_name", "text_color", "background_color", "background_color_end", "duration_ms", "show_loader", "loader_color"].forEach(function (key) {
		assert.equal((splashScreen.match(new RegExp("splash\\[" + key + "\\]|['\\\"]" + key + "['\\\"]", "g")) || []).length >= 1, true, "Splash Screen must preserve the " + key + " field.");
	});
	assert.match(splashScreen, /data-splash-overlay[\s\S]*data-splash-replay/, "Splash Screen must expose an animated preview and a replay action.");
	const splashScript = fs.readFileSync(path.join(pluginRoot, "admin", "assets", "splash-screen.js"), "utf8");
	assert.match(splashScript, /duration_ms[\s\S]*--mobishop-splash-duration[\s\S]*is-playing[\s\S]*is-finished/, "Splash preview timing must follow the saved duration.");
	assert.match(homeBuilderCss, /--mobishop-picker-accent:\s*#2f806e;[\s\S]*\.mobishop-element-group:hover,[\s\S]*border-color:\s*var\(--mobishop-picker-accent\);[\s\S]*\.mobishop-element-group__identity \.dashicons\s*\{[\s\S]*color:\s*var\(--mobishop-picker-accent\);/, "Add Element icons, focus, and selection states must use MobiShop green.");
	assert.match(homeBuilderCss, /\.mobishop-element-group__identity \.dashicons\s*\{[^}]*display:\s*grid;[^}]*place-items:\s*center;/, "Every Add Element icon must stay centered inside its tile.");
	assert.match(homeBuilderCss, /\.mobishop-element-group__identity strong\s*\{[^}]*display:\s*block;[^}]*color:\s*#1d2327;[^}]*text-align:\s*center;/, "Every Add Element tile must keep its element name visible and centered.");
	assert.match(homeBuilderCss, /\.mobishop-element-picker__content\s*\{[^}]*grid-template-columns:\s*repeat\(2,\s*minmax\(0,\s*1fr\)\)[^}]*overflow-y:\s*scroll;[^}]*scrollbar-gutter:\s*stable;/, "Add Elements must use two large cards per row with its own always-visible scroll rail.");
	assert.match(homeBuilderCss, /\.mobishop-element-group__summary\s*\{[^}]*min-height:\s*176px;/, "Add Element cards must be tall enough to show their icon and complete name clearly.");
	assert.match(homeBuilderCss, /\.mobishop-element-group__identity \.dashicons\s*\{[^}]*width:\s*48px;[^}]*height:\s*48px;/, "Add Element icons must use the larger readable size.");
	assert.match(homeBuilderCss, /\.mobishop-builder-cards-scroll::\-webkit-scrollbar[\s\S]*background:\s*var\(--mobishop-picker-accent,\s*#2f806e\)/, "The builder content rail must expose a visible branded scrollbar.");
	const homeBuilderTemplate = readAsset("../pages/home-builder.php");
	const categoryDefinition = homeBuilderTemplate.slice(homeBuilderTemplate.indexOf("$element_categories = array("), homeBuilderTemplate.indexOf("$element_category_by_type = array();"));
	assert.equal((categoryDefinition.match(/'label'\s*=>\s*__\(/g) || []).length, 4, "Add Elements must use four concise categories in addition to All.");
	["app_header", "hero_slider", "image_banner", "banner_grid", "video_banner", "category_grid", "product_carousel", "product_grid", "brand_carousel", "bundle_collection", "section_header", "text_block", "quick_links", "promo_strip", "coupon_banner", "countdown", "divider", "spacer"].forEach(function (type) {
		assert.match(categoryDefinition, new RegExp("\\b" + type + "\\b"), type + " must be assigned to an Add Elements category.");
	});
	assert.doesNotMatch(homeBuilderCss.slice(homeBuilderCss.indexOf(".mobishop-element-picker,"), homeBuilderCss.indexOf(".mobishop-builder-essentials")), /#2271b1|#f0f6fc|rgba\(34,\s*113,\s*177/, "The Add Elements picker must not retain WordPress blue styling.");
	assert.match(homeScript, /settings\.image_size[\s\S]*settings\.item_size/, "Category Grid and Quick Links image sizes must update the live preview.");
	assert.match(homeScript, /activeInsertionBlock[\s\S]*insertAdjacentHTML\("afterend", html\)[\s\S]*is-insertion-target/, "Add Element must insert directly below the element selected by the user.");
	assert.match(homeScript, /product_wishlist_icon_variant[\s\S]*product_wishlist_icon_size[\s\S]*product_wishlist_background_size[\s\S]*product_wishlist_position[\s\S]*product_wishlist_show_background[\s\S]*product_wishlist_background_color[\s\S]*product_wishlist_radius[\s\S]*product_wishlist_icon_color/, "Every product Wishlist appearance control must update the Home preview.");
	assert.match(homeScript, /quick_add_icon_style/, "Quick Add icon style must update the Home preview.");
	assert.match(homeScript, /Date\.parse\(settings\.ends_at[\s\S]*settings\.expired_text[\s\S]*countdownDays[\s\S]*countdownSeconds/, "Countdown must use its real end date and expired label in the preview.");
	assert.match(countdownBlockSource, /visible_units[\s\S]*days_hours[\s\S]*days_hours_minutes[\s\S]*days_hours_minutes_seconds[\s\S]*show_days[\s\S]*show_seconds/, "Countdown must save one cumulative unit choice and still publish the legacy unit flags for installed app versions.");
	assert.doesNotMatch(countdownBlockSource, /foreach\s*\(\s*array\(\s*'days'\s*=>\s*'Show Days'/, "Countdown must no longer render four independent On/Off unit controls.");
	assert.match(homeScript, /items_alignment/, "Category Grid alignment setting must be read by the preview.");
	assert.match(homeScript, /is-align-/, "Category Grid alignment class must be rendered by the preview.");
	assert.match(homeBuilderCss, /is-editorial_mosaic/, "Category Grid editorial mosaic must update the preview.");
	assert.match(homeBuilderCss, /is-full_width_banners/, "Category Grid full-width banners must update the preview.");
	assert.match(homeScript, /enable_transition[\s\S]*settings\.messages[\s\S]*change_every[\s\S]*transition_effect/, "Promo Strip rotating messages and transition controls must update the preview.");
	assert.match(homeScript, /visible_units[\s\S]*days_hours_minutes_seconds[\s\S]*showCountdownDays[\s\S]*showCountdownSeconds[\s\S]*layout_style/, "Countdown cumulative unit dropdown and layout style must update the preview while retaining legacy flag fallback.");
	assert.match(homeScript, /settings\.video_url[\s\S]*settings\.auto_play[\s\S]*settings\.muted[\s\S]*settings\.loop[\s\S]*playsinline/, "Video URL and every playback switch must update the preview video.");
	assert.match(homeScript, /settings\.auto_play[\s\S]*Date\.now\(\) \/ numberInRange\(settings\.interval_ms/, "Hero Slider autoplay and interval must control its selected preview slide.");
	["shadow", "icon_size", "icon_background", "icon_radius", "search_icon_color", "account_style", "account_label", "account_icon_size"].forEach(function (key) {
		assert.ok(homeScript.slice(homeScript.indexOf("function renderAppHeader"), homeScript.indexOf("function renderBlock")).includes("settings." + key), "App Header " + key + " must update the Home preview.");
	});
	assert.match(liveEndpoint, /home-layout\/preview[\s\S]*preview_home_layout[\s\S]*MobiShop_Block_Registry::normalize[\s\S]*MobiShop_Block_Registry::build_api_block/, "Unsaved Home settings must use the same normalized API builder as Flutter.");
	assert.match(liveEndpoint, /'version'\s*=>\s*4[\s\S]*'page'\s*=>\s*'home'[\s\S]*'locale'[\s\S]*'updated_at'[\s\S]*'blocks'/, "The live Home preview must return a complete Flutter Home layout instead of a blocks-only fragment.");
	assert.match(adminSource, /livePreviewEndpoint[\s\S]*restNonce/, "The Home Builder must receive its protected live runtime endpoint.");
	assert.match(homeScript, /livePreviewEndpoint[\s\S]*X-WP-Nonce[\s\S]*JSON\.stringify\(\{ blocks: serializeBlocks\(\) \}\)/, "Source and ID changes must refresh real preview data without saving.");
	assert.match(homeScript, /function loadRuntimePreview\(\)[\s\S]*getElementById\("mobishop-flutter-preview"\)[\s\S]*return;/, "The hidden HTML Home preview must not duplicate Flutter's expensive initial runtime query.");
	assert.match(homeScript, /function requestLiveRuntimePreview\(\)[\s\S]*getElementById\("mobishop-flutter-preview"\)[\s\S]*return;/, "The hidden HTML Home preview must not duplicate Flutter's live product queries.");
	assert.match(flutterHomePreviewBridge, /setTimeout\(function \(\) \{[\s\S]*refresh\(false\);[\s\S]*\}, 140\)/, "Rapid Home field changes must be debounced before rebuilding product data.");
	assert.match(pageScript, /products_per_page[\s\S]*filter_price[\s\S]*filter_sale[\s\S]*filter_brand[\s\S]*show_thumbnails[\s\S]*guest_title[\s\S]*show_addresses[\s\S]*show_profile/, "All previously disconnected page fields must update their live previews.");
}

function categoryGeneralSettings() {
	  const field = (name, value, type = "text") => `<input type="${type}" name="category_general[${name}]" value="${value}">`;
	  return `<section class="mobishop-category-general">
	    <select name="category_general[navigation_mode]"><option value="expand_inline" selected>Expand inline</option><option value="separate_page">Separate page</option></select>
	    <select name="category_general[category_layout]"><option value="default" selected>Default Layout</option><option value="visual_grid">Two-column Cards</option><option value="circular_grid">Circular Grid</option><option value="compact_grid">Compact Grid</option><option value="sidebar">Sidebar</option></select>
	    <select name="category_general[grid_columns]"><option value="2" selected>2</option><option value="3">3</option><option value="4">4</option></select>
	    ${field("card_radius", 17, "range")}${field("card_gap", 10, "range")}${field("card_width_percent", 100, "range")}${field("card_height", 0, "range")}${field("margin_top", 0, "range")}${field("margin_bottom", 0, "range")}<input type="checkbox" name="category_general[show_arrow]" value="1" checked>
	    ${field("page_background_color", "#F7F8FA", "color")}${field("element_background_color", "#FFFFFF", "color")}${field("card_background_color", "#FFFFFF", "color")}
	    ${field("card_shadow_color", "#000000", "color")}${field("card_shadow_strength", 10, "range")}${field("card_shadow_blur", 12, "range")}${field("card_shadow_offset_y", 4, "number")}
	    <select name="category_general[card_style]"><option value="outlined" selected>Outlined</option><option value="elevated">Elevated</option></select>
	    ${field("image_size", 68, "range")}${field("image_radius", 18, "range")}${field("image_scale", 100, "range")}
	    ${field("border_width", 0, "number")}${field("border_color", "#DDE5E2", "color")}${field("background_color", "#FFFFFF", "color")}
	    ${field("image_text_gap", 10, "range")}${field("font_size", 16, "range")}${field("font_color", "#1F2933", "color")}${field("line_height", 125, "range")}
	    <select name="category_general[image_shape]"><option value="rounded" selected>Rounded</option><option value="circle">Circle</option></select>
	    <select name="category_general[image_fit]"><option value="contain" selected>Contain</option></select>
	    <select name="category_general[image_effect]"><option value="none" selected>None</option></select>
	    <select name="category_general[image_position]"><option value="center" selected>Center</option></select>
	    <select name="category_general[font_weight]"><option value="800" selected>800</option><option value="400">400</option></select>
	    <select name="category_general[text_align]"><option value="start" selected>Start</option><option value="center">Center</option></select>
	    <select name="category_general[text_max_lines]"><option value="2" selected>2</option><option value="3">3</option></select>
	  </section>`;
}

function categoryRow(id, name, hasChildren = false) {
  const child = hasChildren ? `<div class="mobishop-category-children" hidden><ul class="mobishop-category-list">${categoryRow(id + 10, `${name} Child`)}</ul></div>` : "";
	  return `<li class="mobishop-category-row" data-term-id="${id}" data-default-name="${name}" data-default-image="https://example.com/default-${id}.jpg">
	    <div class="mobishop-category-card">
	      <span class="mobishop-category-handle"></span>
	      ${hasChildren ? '<button type="button" class="mobishop-category-expand" aria-expanded="false">Expand</button>' : ""}
	      <div class="mobishop-category-image"><img src="https://example.com/category-${id}.jpg" alt=""></div>
	      <div class="mobishop-category-name"><input class="mobishop-category-name-input" name="categories[${id}][name]" value="${name}"></div>
	      <input class="mobishop-category-order" name="categories[${id}][order]" value="0">
	      <input class="mobishop-category-image-id" name="categories[${id}][image_id]" value="0">
	      <div class="mobishop-category-image-actions"><button type="button" class="mobishop-category-image-button" aria-pressed="false">Choose image</button><button type="button" class="mobishop-category-image-clear is-active" aria-pressed="true">Clear</button></div>
	      <label class="mobishop-category-visibility mobishop-page-master-toggle"><input type="hidden" name="categories[${id}][hidden]" value="1"><input type="checkbox" name="categories[${id}][hidden]" value="0" checked><span class="mobishop-toggle-state"></span></label>
	    </div>${child}
	  </li>`;
}

function runCategoryBuilderTest() {
  const markup = `<!doctype html><html><body><div class="mobishop-category-builder">
	    <div class="mobishop-category-phone__screen"><div id="mobishop-category-live-preview"></div></div>
	    <div class="mobishop-category-editor"><form><section class="mobishop-category-element"><input class="mobishop-category-element-enabled" type="checkbox" checked>${categoryGeneralSettings()}<div class="mobishop-category-items"><ul class="mobishop-category-list">${categoryRow(1, "Clothes", true)}${categoryRow(2, "Toys")}</ul></div></section></form></div>
  </div></body></html>`;
  const dom = new JSDOM(markup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const { window } = dom;
  const $ = createJQuery(window);
  window.$ = window.jQuery = $;
  $.fn.sortable = function (options) {
    return this.each(function () { this.mobishopSortableOptions = options; });
  };

  let mediaSelect;
  window.wp = {
    media() {
      return {
        on(event, callback) { if (event === "select") mediaSelect = callback; },
        open() { mediaSelect(); },
        state() {
          return { get() { return { first() { return { toJSON() { return { id: 99, url: "https://example.com/custom.jpg", sizes: { thumbnail: { url: "https://example.com/custom-thumb.jpg" } } }; } }; } }; } };
        },
      };
    },
  };

  window.eval(readAsset("category-builder.js"));
  assert.equal(window.mobishopCategoryBuilderBooted, true, "Category Builder must boot.");
  assert.equal(window.document.querySelectorAll(".mobishop-category-visibility.mobishop-page-master-toggle").length, 3, "Every category and subcategory must use the shared On/Off toggle.");
  assert.equal(window.document.querySelectorAll(".mobishop-category-visibility .mobishop-toggle-state").length, 3, "Every visibility toggle must expose the shared On/Off state label.");
  assert.equal(window.document.querySelectorAll(".mobishop-category-preview-branch").length, 2, "Root categories must render as app-style rows.");
  assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 0, "Subcategories start collapsed.");
  assert.equal(window.document.querySelectorAll(".mobishop-category-image-actions button:not([hidden])").length, 6, "Both image-source buttons must remain visible for every category and subcategory.");
  assert.equal(window.document.querySelector(".mobishop-category-preview-expand .mobishop-category-preview-material-icon").textContent.codePointAt(0), 0xF82B, "Fallback category rows must use Flutter's keyboard_arrow_down_rounded glyph.");
  assert.equal(window.document.querySelector(".mobishop-category-preview-chevron").textContent.codePointAt(0), 0xF63B, "Fallback leaf rows must use Flutter's chevron_right_rounded glyph.");
  assert.doesNotMatch(readAsset("category-builder.js"), /<span>⌄<\/span>|mobishop-category-preview-chevron">‹/, "Fallback category rows must not substitute Unicode lookalikes for Flutter icons.");
  assert.match(readAsset("category-builder.css"), /MobiShop Category Material Icons[\s\S]*MaterialIcons-Regular\.otf[\s\S]*mobishop-category-preview-expand[^}]*background:\s*transparent/, "Fallback arrows must use the bundled Flutter font without the old filled circle.");

	const layout = window.document.querySelector('[name="category_general[category_layout]"]');
	["visual_grid", "circular_grid", "compact_grid", "sidebar", "default"].forEach((value) => {
		layout.value = value;
		layout.dispatchEvent(new window.Event("change", { bubbles: true }));
		assert.ok(window.document.querySelector(`.mobishop-category-preview-content.is-layout-${value}`), `${value} must change the live category preview.`);
		assert.ok(window.document.querySelector(`.mobishop-category-items[data-category-layout="${value}"]`), `${value} must change the Categories & Subcategories editor layout immediately.`);
	});
	assert.equal(window.document.querySelectorAll('[name="category_general[category_layout]"] option').length, 5, "Category must expose Default plus four alternative layouts.");
	const navigationMode = window.document.querySelector('[name="category_general[navigation_mode]"]');
	navigationMode.value = "expand_inline";
	navigationMode.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.ok(window.document.querySelector(".mobishop-category-preview-content.is-opening-expand_inline"), "Expand-in-page mode must change the preview immediately.");
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-branch.is-expanded .mobishop-category-preview-child").length, 1, "Expand-in-page mode must immediately preview subcategories inside the same category card.");
	navigationMode.value = "separate_page";
	navigationMode.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.ok(window.document.querySelector(".mobishop-category-preview-content.is-opening-separate_page"), "Separate-page mode must change the preview immediately.");
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 0, "Separate-page mode must keep child categories outside the current preview page.");
	navigationMode.value = "expand_inline";
	navigationMode.dispatchEvent(new window.Event("change", { bubbles: true }));
	click(window, window.document.querySelector(".mobishop-category-preview-expand"));

	const elementBackground = window.document.querySelector('[name="category_general[element_background_color]"]');
	elementBackground.value = "#fff4e8";
	elementBackground.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-content").style.backgroundColor, "rgb(255, 244, 232)", "Category element background must update the live preview independently.");
	const pageBackground = window.document.querySelector('[name="category_general[page_background_color]"]');
	pageBackground.value = "#eef1f4";
	pageBackground.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.getElementById("mobishop-category-live-preview").style.backgroundColor, "rgb(238, 241, 244)", "Category page background must remain separate from the element background.");
	const cardWidth = window.document.querySelector('[name="category_general[card_width_percent]"]');
	cardWidth.value = "76";
	cardWidth.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-branch").style.width, "76%", "Card width must update the live preview.");
	const cardHeight = window.document.querySelector('[name="category_general[card_height]"]');
	cardHeight.value = "96";
	cardHeight.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-root").style.height, "96px", "Card height must update the live preview.");
	const showArrow = window.document.querySelector('[name="category_general[show_arrow]"]');
	showArrow.checked = false;
	showArrow.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-expand, .mobishop-category-preview-chevron").length, 0, "Turning Show arrow off must remove arrows from the live preview immediately.");
	showArrow.checked = true;
	showArrow.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-expand, .mobishop-category-preview-chevron").length, 2, "Turning Show arrow on must restore arrows in the live preview immediately.");
	const fontSize = window.document.querySelector('[name="category_general[font_size]"]');
	fontSize.value = "18";
	fontSize.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-name").style.fontSize, "18px", "Category product text size must update the live preview.");
	const fontColor = window.document.querySelector('[name="category_general[font_color]"]');
	fontColor.value = "#b83245";
	fontColor.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-name").style.color, "rgb(184, 50, 69)", "Category product text color must update the live preview.");
	const fontWeight = window.document.querySelector('[name="category_general[font_weight]"]');
	fontWeight.value = "400";
	fontWeight.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-name").style.fontWeight, "400", "Category product text weight must update the live preview.");
	const textAlign = window.document.querySelector('[name="category_general[text_align]"]');
	textAlign.value = "center";
	textAlign.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-name").style.textAlign, "center", "Category product text alignment must update the live preview.");
	const maxLines = window.document.querySelector('[name="category_general[text_max_lines]"]');
	maxLines.value = "3";
	maxLines.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-name").style.webkitLineClamp, "3", "Category product text line count must update the live preview.");
	const marginTop = window.document.querySelector('[name="category_general[margin_top]"]');
	marginTop.value = "18";
	marginTop.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(window.document.querySelector(".mobishop-category-preview-content").style.transform, "translateY(-18px)", "Merge up must pull Category content toward the section above.");

  click(window, window.document.querySelector(".mobishop-category-expand"));
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 1, "Editor expansion must be reflected by the live inline-opening preview.");

	  const size = window.document.querySelector('[name="category_general[image_size]"]');
  size.value = "96";
  size.dispatchEvent(new window.Event("input", { bubbles: true }));
  assert.equal(window.document.querySelector(".mobishop-category-preview-root .mobishop-category-preview-image").style.width, "78px", "Preview must clamp category art to the app row width.");
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 1, "Live settings must preserve the currently expanded inline category.");

  click(window, window.document.querySelector(".mobishop-category-preview-expand"));
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 0, "Selecting an expanded root category must collapse its inline subcategories.");
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-branch").length, 2, "Root categories must remain visible in expand-in-page mode.");
	click(window, window.document.querySelector(".mobishop-category-preview-expand"));
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 1, "Selecting the collapsed root again must expand its inline subcategories.");
	click(window, window.document.querySelector(".mobishop-category-preview-expand"));
	assert.equal(window.document.querySelectorAll(".mobishop-category-preview-child").length, 0, "A second click must collapse the inline subcategories again.");

	  const appName = window.document.querySelector('[name="categories[1][name]"]');
	  appName.value = "Kids Clothes";
	  appName.dispatchEvent(new window.Event("input", { bubbles: true }));
	  assert.match(window.document.querySelector(".mobishop-category-preview-name").textContent, /Kids Clothes/, "App-only names must update the preview instantly.");

  click(window, window.document.querySelector(".mobishop-category-image-button"));
  assert.match(window.document.querySelector(".mobishop-category-image img").src, /custom-thumb\.jpg$/, "Choosing media must update the editor image.");
  assert.match(window.document.querySelector(".mobishop-category-preview-image img").src, /custom-thumb\.jpg$/, "Choosing media must update the phone preview.");
  assert.equal(window.document.querySelector(".mobishop-category-image-button").getAttribute("aria-pressed"), "true", "The custom image source button must show its active state.");
  click(window, window.document.querySelector(".mobishop-category-image-clear"));
  assert.match(window.document.querySelector(".mobishop-category-image img").src, /default-1\.jpg$/, "Clear must restore the WooCommerce image.");
  assert.equal(window.document.querySelector(".mobishop-category-image-clear").getAttribute("aria-pressed"), "true", "The WooCommerce image source button must show its active state.");

  const shown = window.document.querySelector('[name="categories[2][hidden]"][type="checkbox"]');
  shown.checked = false;
  shown.dispatchEvent(new window.Event("change", { bubbles: true }));
  assert.equal(window.document.querySelectorAll(".mobishop-category-preview-branch").length, 1, "Turning Show off must remove the branch from preview.");

	  const rootList = window.document.querySelector(".mobishop-category-items > .mobishop-category-list");
  const rows = rootList.children;
  rootList.insertBefore(rows[1], rows[0]);
  rootList.mobishopSortableOptions.update.call(rootList);
  assert.equal(rootList.firstElementChild.querySelector(".mobishop-category-order").value, "0", "Sorting must recalculate sibling order.");
  assert.equal(rootList.lastElementChild.querySelector(".mobishop-category-order").value, "1", "Sorting must keep the next sibling order.");

	  console.log("Category Builder: one element, general settings, app overrides and sorting passed.");
}

function runPageBuilderTest() {
  const storeSource = fs.readFileSync(path.join(pluginRoot, "includes", "class-mobishop-page-layout-store.php"), "utf8");
  assert.match(storeSource, /self::field\( 'background_color', __\( 'Background color'.*'color', '#FFFFFF' \)/, "Every page element must receive one real background color picker.");
  assert.doesNotMatch(storeSource, /Element background \(blank = transparent\)/, "The obsolete duplicate text background field must be removed.");
  assert.match(storeSource, /'no_shadow' => __\( 'No shadow'/, "Card style settings must include an explicit no-shadow option.");
  assert.match(storeSource, /\$quick_add_keys = array\([^\n]*'quick_add_background_size'[^\n]*'product_wishlist_background_size'[^\n]*\)/, "Every product grid must expose complete Quick Add and Wishlist appearance settings.");
  assert.match(storeSource, /\$wishlist_grid_keys = array_merge\( \$quick_add_keys/, "Wishlist must reuse the complete Quick Add settings.");
  assert.doesNotMatch(storeSource, /self::element\( 'account_menu'[\s\S]{0,500}Menu style/, "Account menu must not expose an unimplemented layout control.");
  const wishlistSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "wishlist", "presentation", "wishlist_screen.dart"), "utf8");
  assert.match(wishlistSource, /settings\s*\.number\('columns', 2\)/, "Wishlist columns must be consumed by the mobile grid.");
  assert.match(wishlistSource, /settings\.string\(\s*'title',[\s\S]{0,120}copy\.emptyTitle/, "Wishlist empty-state copy must be consumed by the shared state renderer.");
  assert.match(wishlistSource, /wishlist_preview_state[\s\S]*_buildSignInState[\s\S]*_buildEmptyState[\s\S]*_buildProductState/, "The Flutter preview must independently render all three Wishlist states.");
  assert.match(wishlistSource, /child: CatalogRecommendations\([\s\S]*repository: catalogRepository,/, "Wishlist must pass the connected catalog to recommendations.");
  assert.match(recommendationSource, /widget\s*\.repository\s*\.getProducts\([\s\S]*\.timeout\(const Duration\(seconds: 8\)\)[\s\S]*onPressed: _retry/, "Shared recommendations must bound requests and expose a retry action.");
  assert.doesNotMatch(wishlistSource, /_previewWishlistProducts/, "The preview must not restore invented wishlist recommendations.");
  assert.match(wishlistSource, /settings\.boolean\('quick_add_enabled', true\)/, "Wishlist must consume its own Quick Add setting.");
  assert.match(wishlistSource, /quick_add_icon_variant/, "Wishlist must consume Quick Add appearance settings.");
  const catalogWrapperSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "catalog", "presentation", "widgets", "catalog_product_card.dart"), "utf8");
  assert.match(catalogWrapperSource, /shared == null \|\| sharedStyleOverrides\.isEmpty\s*\?\s*shared \?\? settings/, "The Catalog card keeps its regular settings fallback without explicit section overrides.");
  assert.match(catalogWrapperSource, /\.\.\.shared\.settings,\s*\.\.\.sharedStyleOverrides,/, "Explicit section settings only replace the matching shared card options.");
  const catalogCardSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "shared", "widgets", "product", "store_product_card.dart"), "utf8");
  assert.match(catalogCardSource, /settings\?\.boolean\('quick_add_enabled', true\)/, "Catalog Product Grid must consume its own Quick Add setting.");
  assert.match(catalogCardSource, /quick_add_background_color/, "Catalog Product Grid must consume Quick Add appearance settings.");
  assert.match(catalogCardSource, /quick_add_background_size/, "Catalog Product Grid must consume the independent Quick Add background size.");
  assert.match(catalogCardSource, /product_wishlist_background_size/, "Catalog Product Grid must consume the product wishlist appearance settings.");
  assert.match(catalogCardSource, /quick_add_position/, "Catalog Product Grid must apply the saved Quick Add corner.");
  assert.match(catalogCardSource, /product_wishlist_position/, "Catalog Product Grid must apply the saved wishlist corner.");
  const homeBlockSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "home", "presentation", "widgets", "home_block_widgets.dart"), "utf8");
  assert.match(homeBlockSource, /quickAddProductId: quickAddEnabled \? product\.id : null/, "Home product elements must consume their own Quick Add setting.");
  const productScreenSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "product", "presentation", "product_detail_screen.dart"), "utf8");
  const productImageSwiperSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "shared", "widgets", "product", "product_image_swiper.dart"), "utf8");
  assert.match(storeSource, /self::field\( 'tabs_json'[\s\S]*'tabs'[\s\S]*overview[\s\S]*reviews[\s\S]*recommend/, "Product Tabs must save a repeatable list instead of three fixed labels.");
  assert.match(productScreenSource, /_productTabConfigs[\s\S]*ListView\.builder[\s\S]*widget\.onSelected\(tab\.target\)/, "The mobile Product Tabs row must support a scrollable, variable number of tappable tabs.");
  assert.match(productScreenSource, /Scrollable\.ensureVisible[\s\S]*variationsKey[\s\S]*descriptionKey[\s\S]*reviewsKey[\s\S]*recommendKey/, "Every Product Tab target must scroll to its real product section.");
  assert.match(recommendationSource, /snapshot\.hasError[\s\S]*?related-products-retry[\s\S]*?onPressed:\s*_retry/, "Both recommendation pages must preserve the retry action after a failed catalog read.");
  assert.match(productScreenSource, /return CatalogRecommendations\(\s*repository:\s*repository,\s*relatedTo:\s*product,/, "Product recommendations must receive the connected catalog and current product in preview and app.");
  assert.match(recommendationSource, /categoryIds:\s*widget\.relatedTo\?\.categories\.map[\s\S]*?excludeIds:\s*\[if \(widget\.relatedTo case final product\?\) product\.id\]/, "Related products must request matching categories and exclude the product being viewed.");
  assert.doesNotMatch(productScreenSource + recommendationSource, /_previewRelatedProducts/, "The preview must not restore invented related products.");
  assert.match(productImageSwiperSource, /PageView\.builder[\s\S]*onPageChanged[\s\S]*showIndicator/, "The shared product image control must swipe gallery images directly on a product card.");
  assert.match(catalogCardSource, /enable_image_swipe[\s\S]*ProductImageSwiper/, "Catalog and related product cards must consume the image-swipe On/Off setting.");
  assert.match(wishlistSource, /enable_image_swipe[\s\S]*ProductImageSwiper/, "Wishlist products and recommendations must consume the image-swipe On/Off setting.");
  assert.match(homeBlockSource, /imageSwipeEnabled[\s\S]*ProductCard/, "Home Product Grid and Product Carousel must pass image-swipe settings into the shared product card.");
	const pageTemplateSource = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "page-builder.php"), "utf8")
		+ fs.readFileSync(path.join(pluginRoot, "admin", "partials", "page-builder-fields.php"), "utf8");
	const sharedToolbarSource = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "builder-toolbar.php"), "utf8");
	assert.match(pageTemplateSource, /wishlist_preview_state[\s\S]*Sign-in Wishlist[\s\S]*Empty Wishlist Settings[\s\S]*Product Wishlist[\s\S]*data-wishlist-state/, "Wishlist access choices must expose three independent state editor cards beneath them.");
	assert.match(pageTemplateSource, /data-instance-id[\s\S]*mobishop-page-duplicate[\s\S]*mobishop-page-remove/, "Every Wishlist state element must expose duplicate-under-current and removable repeated instances.");
	assert.match(readAsset("page-builder.js"), /duplicateWishlistElement[\s\S]*dataset\.instanceId[\s\S]*insertAdjacentElement\("afterend"/, "Duplicating a Wishlist element must insert a unique copy directly below the selected element.");
	assert.match(readAsset("page-builder.js"), /applyWishlistPreviewState[\s\S]*data-wishlist-state[\s\S]*wishlist_preview_state[\s\S]*mobishop:page-layout-changed/, "Selecting a Wishlist state must show its settings and refresh the live Flutter preview.");
	assert.doesNotMatch(readAsset("page-builder.js"), /applyWishlistPreviewState\(\{\s*open:\s*true\s*\}\)/, "Selecting a Wishlist state must not expand its settings card.");
	assert.match(pageTemplateSource, /\$mobishop_toolbar_show_add = 'wishlist' === \$page/, "Wishlist must place Add Element in the same shared top toolbar as Home Page.");
	assert.doesNotMatch(pageTemplateSource, /mobishop-wishlist-element-toolbar/, "Wishlist must not keep the old permanent Add Element row below its state choices.");
	assert.match(pageTemplateSource, /mobishop-wishlist-element-picker[\s\S]*data-wishlist-add-type[\s\S]*data-wishlist-state/, "The top Wishlist Add Element action must open a state-aware element picker.");
	assert.match(readAsset("page-builder.js"), /openWishlistPicker[\s\S]*data-wishlist-add-type[\s\S]*source\.dataset\.wishlistState !== wishlistPreviewState\(\)/, "Wishlist Add Element must stay inside the currently selected state without switching states.");
	assert.match(fs.readFileSync(path.join(pluginRoot, "admin", "partials", "page-builder-fields.php"), "utf8"), /mobishop-product-tabs-editor[\s\S]*mobishop-product-tab-target[\s\S]*mobishop-product-tab-add/, "The shared field renderer must preserve Product Tabs labels, destinations, visibility, remove, and Add tab controls.");
	assert.match(readAsset("page-builder.js"), /syncProductTabs[\s\S]*slice\(0, 10\)[\s\S]*mobishop-product-tab-add[\s\S]*length < 10/, "Product Tabs must save and preview up to ten merchant-defined tabs.");
	assert.match(readAsset("admin-theme.css"), /\.mobishop-wishlist-access-mode \.mobishop-category-navigation-modes span\s*\{[\s\S]*min-height:\s*60px;[\s\S]*grid-template-areas:[\s\S]*"icon title"[\s\S]*"description description";[\s\S]*padding:\s*12px 16px;/, "All four Wishlist choices must keep their icon beside the title and use the same compact height.");
	assert.match(readAsset("admin-theme.css"), /Field values stay visually secondary[\s\S]*font-size:\s*13px\s*!important;[\s\S]*font-weight:\s*400\s*!important;/, "All CMS field values must use the smaller regular-weight typography.");
	assert.match(pageTemplateSource, /\$mobishop_toolbar_show_restore = true/, "Every shared page must request the defaults action from the common toolbar.");
	assert.match(sharedToolbarSource, /name="restore_defaults"[\s\S]*Restore Defaults/, "The shared toolbar must render the generic confirmed defaults action without Product wording.");
	assert.match(storeSource, /public function reset_layout\( string \$page \): bool[\s\S]*delete_option\( self::OPTION_PREFIX \. \$page \)/, "The defaults action must delete only the selected page option.");
	assert.match(pageTemplateSource, /mobishop-product-position/, "Product icon positions must use the visual product-card selector.");
	const settingsSectionsSource = fs.readFileSync(path.join(pluginRoot, "admin", "assets", "settings-sections.js"), "utf8");
	assert.match(settingsSectionsSource, /enhanceProductPositions/, "Home product elements must receive the same visual position selector.");
	const layoutProviderSource = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "page_builder", "presentation", "providers", "cms_page_layout_providers.dart"), "utf8");
	assert.match(layoutProviderSource, /previewJson != null[\s\S]*CmsPageLayout\.fromJson\(previewJson\)/, "Preview edits must be applied immediately through the shared bridge.");
	assert.match(layoutProviderSource, /finally[\s\S]*ref\.mounted[\s\S]*Timer\(const Duration\(seconds: 15\)[\s\S]*ref\.invalidateSelf\(\)/, "Live CMS refresh must wait for the previous request to settle and stop after disposal.");
	assert.match(pageTemplateSource, /Colors & appearance/, "Page element backgrounds must be grouped in Colors & Appearance.");
	const homeTemplateSource = fs.readFileSync(path.join(pluginRoot, "admin", "templates", "block-template.php"), "utf8");
	assert.equal((homeTemplateSource.match(/\[settings\]\[block_background\]/g) || []).length, 1, "Every Home element must render exactly one shared background control.");
	assert.match(homeTemplateSource, /mobishop-builder-settings-content[\s\S]*\[settings\]\[block_background\]/, "The Home element background must live with the sectioned element settings.");
	const registrySource = fs.readFileSync(path.join(pluginRoot, "includes", "class-mobishop-block-registry.php"), "utf8");
	assert.doesNotMatch(registrySource, /'key'\s*=>\s*'block_background'/, "Schema blocks must not duplicate the shared Home element background control.");
	const categoryTemplateSource = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "category-builder.php"), "utf8");
	assert.match(categoryTemplateSource, /Colors & Appearance[\s\S]*Background color[\s\S]*category_general\[element_background_color\]/, "Category element background must use the same label and Colors & Appearance section.");
  assert.doesNotMatch(pageTemplateSource, /Product General Settings/, "Quick add must not live in a separate global section.");
  assert.doesNotMatch(pageTemplateSource, /product_quick_add_enabled/, "The obsolete global quick-add control must be removed.");
  assert.match(storeSource, /product_grid_fields\(\)[\s\S]*self::field\( 'quick_add_enabled'/, "The single Catalog Product Grid definition must own its quick-add settings.");
  assert.match(storeSource, /\$wishlist_grid_keys = array_merge\( \$quick_add_keys/, "Wishlist Products must own its quick-add settings.");
  const markup = `<!doctype html><html><body>
    <div class="mobishop-page-builder" data-page="catalog">
      <div id="mobishop-page-live-preview"></div>
      <form><div class="mobishop-page-builder-blank"></div>
      <div class="mobishop-wishlist-access-mode">
        <label class="mobishop-wishlist-access-option"><input type="radio" name="layout[settings][wishlist_access_mode]" value="guest"><span>Guest wishlist</span></label>
        <label class="mobishop-wishlist-access-option"><input type="radio" name="layout[settings][wishlist_access_mode]" value="sign_in_required" checked><span>Sign in required</span></label>
      </div>
      <section class="mobishop-page-card mobishop-page-card--locked" data-element="header">
        <div class="mobishop-page-card__header"><button type="button" class="mobishop-page-expand">Open</button></div>
        <div class="mobishop-page-card__body" hidden><input name="layout[header][height]" value="64"></div>
        <input type="checkbox" name="layout[header][enabled]" checked>
      </section>
      <div id="mobishop-page-elements">
        <section class="mobishop-page-card" data-element="filter_bar"><input name="layout[elements][0][id]" value="filter_bar"><input type="checkbox" name="layout[elements][0][enabled]" checked><span class="mobishop-page-drag"></span></section>
        <section class="mobishop-page-card" data-element="product_grid"><input name="layout[elements][1][id]" value="product_grid"><input type="checkbox" name="layout[elements][1][enabled]" checked><input name="layout[elements][1][settings][columns]" value="3"><input type="checkbox" name="layout[elements][1][settings][quick_add_enabled]" checked><input name="layout[elements][1][settings][quick_add_background_size]" value="12"><span class="mobishop-page-drag"></span></section>
      </div>
      <section class="mobishop-page-card mobishop-page-card--locked" data-element="footer"><input type="checkbox" name="layout[footer][enabled]" checked><input name="layout[footer][height]" value="72"></section>
      </form>
    </div></body></html>`;
  const dom = new JSDOM(markup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const { window } = dom;
  const $ = createJQuery(window);
  window.$ = window.jQuery = $;
  $.fn.sortable = function (options) { return this.each(function () { this.mobishopSortableOptions = options; }); };
  window.eval(readAsset("page-builder.js"));
  assert.ok(window.document.querySelector(".mobishop-page-preview-header"), "The fixed page header must render in preview.");
  assert.ok(window.document.querySelector(".mobishop-page-preview-footer"), "The fixed page footer must render in preview.");
  assert.equal(window.document.querySelectorAll(".mobishop-page-preview-element").length, 2, "Page-specific elements must render in preview.");
  assert.ok(window.document.querySelectorAll(".mobishop-page-preview-product").length >= 3, "Product grids must render realistic product cards instead of empty squares.");
  const compactQuickAdd = window.document.querySelector(".mobishop-app-quick-add");
  assert.deepEqual([compactQuickAdd.style.width, compactQuickAdd.style.height], ["12px", "12px"], "Quick Add preview must apply a saved background size below 20px to the real circle dimensions.");
  const list = window.document.getElementById("mobishop-page-elements");
  list.insertBefore(list.lastElementChild, list.firstElementChild);
  list.mobishopSortableOptions.update();
  assert.equal(list.firstElementChild.querySelector('input[name$="[id]"]').name, "layout[elements][0][id]", "Reordering must keep submitted indexes valid.");
  assert.equal(window.document.querySelectorAll(".mobishop-page-card--locked .mobishop-page-drag").length, 0, "Fixed header/footer cards must never expose drag handles.");
  const focusedNumber = window.document.querySelector('[name$="[settings][columns]"]');
  focusedNumber.focus();
  assert.equal(window.document.activeElement, focusedNumber, "The numeric field must accept focus.");
  window.document.querySelector(".mobishop-page-builder-blank").dispatchEvent(new window.Event("pointerdown", { bubbles: true }));
  assert.notEqual(window.document.activeElement, focusedNumber, "Clicking empty builder space must release the field so keyboard arrows can scroll.");
  window.document.querySelector('.mobishop-wishlist-access-option [value="guest"] + span').dispatchEvent(new window.MouseEvent("click", { bubbles: true }));
  assert.equal(window.document.querySelector('[name="layout[settings][wishlist_access_mode]"]:checked').value, "guest", "Clicking anywhere on a Wishlist access card must select and submit that mode.");
  console.log("Page Builders: fixed chrome, page elements, preview and sorting passed.");
}

function runWishlistElementPickerTest() {
  const markup = `<!doctype html><html><body>
    <div class="mobishop-page-builder" data-page="wishlist">
      <div id="mobishop-page-live-preview"></div>
      <form>
        <button id="mobishop-add-element" type="button">Add Element</button>
        <input type="radio" name="layout[settings][wishlist_access_mode]" value="sign_in_required" checked>
        <input type="radio" name="layout[settings][wishlist_preview_state]" value="empty" checked>
        <div id="mobishop-page-elements">
          <section class="mobishop-page-card" data-element="empty_state" data-instance-id="empty_state" data-wishlist-state="empty">
            <input class="mobishop-page-element-id" name="layout[elements][0][id]" value="empty_state">
            <input name="layout[elements][0][type]" value="empty_state">
            <div class="mobishop-page-card__header"></div><div class="mobishop-page-card__body" hidden></div>
          </section>
          <section class="mobishop-page-card" data-element="empty_recommendations" data-instance-id="empty_recommendations" data-wishlist-state="empty">
            <input class="mobishop-page-element-id" name="layout[elements][1][id]" value="empty_recommendations">
            <input name="layout[elements][1][type]" value="empty_recommendations">
            <div class="mobishop-page-card__header"></div><div class="mobishop-page-card__body" hidden></div>
          </section>
          <section class="mobishop-page-card" data-element="wishlist_grid" data-instance-id="wishlist_grid" data-wishlist-state="products">
            <input class="mobishop-page-element-id" name="layout[elements][2][id]" value="wishlist_grid">
            <input name="layout[elements][2][type]" value="wishlist_grid">
            <div class="mobishop-page-card__header"></div><div class="mobishop-page-card__body" hidden></div>
          </section>
        </div>
      </form>
      <div id="mobishop-wishlist-element-picker" hidden aria-hidden="true">
        <button type="button" data-mobishop-close-wishlist-picker>Close</button>
        <button type="button" data-wishlist-add-type="empty_state" data-wishlist-state="empty">Empty Wishlist</button>
        <button type="button" data-wishlist-add-type="empty_recommendations" data-wishlist-state="empty">Recommendations</button>
        <button type="button" data-wishlist-add-type="wishlist_grid" data-wishlist-state="products">Wishlist Products</button>
      </div>
    </div>
  </body></html>`;
  const dom = new JSDOM(markup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const { window } = dom;
  const $ = createJQuery(window);
  window.$ = window.jQuery = $;
  $.fn.sortable = function () { return this; };
  window.requestAnimationFrame = (callback) => { callback(); return 1; };
  window.HTMLElement.prototype.scrollIntoView = function () {};
  window.eval(readAsset("page-builder.js"));

  click(window, window.document.getElementById("mobishop-add-element"));
  const picker = window.document.getElementById("mobishop-wishlist-element-picker");
  assert.equal(picker.hidden, false, "The shared top Add Element button must open the Wishlist picker.");
  assert.equal(picker.querySelector('[data-wishlist-state="products"]').hidden, true, "The picker must hide elements from other Wishlist states.");
  click(window, picker.querySelector('[data-wishlist-add-type="empty_recommendations"]'));
  assert.equal(picker.hidden, true, "Choosing an element must close the picker.");
  assert.equal(window.document.querySelectorAll('[data-element="empty_recommendations"]').length, 2, "The chosen element must be inserted into the active Wishlist state.");
  assert.equal(window.document.querySelectorAll('#mobishop-page-elements [data-wishlist-state="products"]').length, 1, "Adding to Empty Wishlist must not change Product Wishlist.");
  console.log("Wishlist top Add Element picker: state filtering and insertion passed.");
}

function runChromeComposerTest() {
  const layout = JSON.stringify({ rows: [{ columns: [{width:25,align:"left",items:["logo"]},{width:50,align:"center",items:[]},{width:25,align:"right",items:["cart"]}] }, { columns: [{width:100,align:"center",items:["search_bar"]}] }] });
  const markup = `<!doctype html><html><body><section class="mobishop-fixed-chrome-card" data-element="header"><input type="checkbox" name="layout[header][enabled]" checked><div class="mobishop-chrome-composer" data-part="header" data-page="home"><div class="mobishop-header-presets"><button data-header-preset="standard"></button><button data-header-preset="search"></button><button data-header-preset="centered"></button><button data-header-preset="page"></button><button data-header-preset="actions"></button></div><input class="mobishop-chrome-layout-json" name="layout[header][settings][layout_json]" value='${layout}'><div class="mobishop-chrome-layout"></div><div class="mobishop-chrome-palette"><div class="mobishop-chrome-palette__items"><button class="mobishop-chrome-item" data-item="logo">Logo</button><button class="mobishop-chrome-item" data-item="cart">Cart</button><button class="mobishop-chrome-item" data-item="search_bar">Search bar</button><button class="mobishop-chrome-item" data-item="support">Support</button><button class="mobishop-chrome-item" data-item="menu">Menu</button><button class="mobishop-chrome-item" data-item="search">Search</button><button class="mobishop-chrome-item" data-item="account">Account</button></div></div><button class="mobishop-chrome-reset"></button></div><section data-item-section="logo"></section><section data-item-section="cart"><div class="mobishop-chrome-icon-choice"><button class="mobishop-chrome-icon-option" data-icon-value="bag">Bag</button><button class="mobishop-chrome-icon-option is-selected" data-icon-value="basket">Basket</button><select class="mobishop-chrome-icon-select" name="layout[header][settings][cart_icon_variant]"><option value="bag">Bag</option><option value="basket" selected>Basket</option></select></div></section><section data-item-section="search_bar"></section><section data-item-section="support"><div class="mobishop-chrome-icon-choice"><button class="mobishop-chrome-icon-option" data-icon-value="chat">Chat</button><button class="mobishop-chrome-icon-option is-selected" data-icon-value="headset">Headset</button><select class="mobishop-chrome-icon-select" name="layout[header][settings][support_icon_variant]"><option value="chat">Chat</option><option value="headset" selected>Headset</option></select></div></section><input name="layout[header][settings][subtitle]" value="Kids"><input name="layout[header][settings][height]" value="112"><input name="layout[header][settings][background_color]" value="#FFFFFF"><input name="layout[header][settings][icon_color]" value="#1F2933"><input name="layout[header][settings][icon_size]" value="24"><select name="layout[header][settings][cart_style]"><option value="circle" selected>Circle</option></select><input name="layout[header][settings][cart_color]" value="#123456"><input name="layout[header][settings][cart_background]" value="#FFFFFF"><input name="layout[header][settings][cart_radius]" value="12"><input name="layout[header][settings][icon_gap]" value="6"><input name="layout[header][settings][row_gap]" value="4"><input name="layout[header][settings][vertical_padding]" value="0"><input name="layout[header][settings][horizontal_padding]" value="16"><input name="layout[header][settings][search_width_percent]" value="100"><input name="layout[header][settings][search_height]" value="40"><input name="layout[header][settings][search_radius]" value="14"><input name="layout[header][settings][search_background]" value="#F1F3F4"><input name="layout[header][settings][search_placeholder]" value="Search products"></section></body></html>`;
  const dom = new JSDOM(markup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const { window } = dom;
  window.document.querySelector(".mobishop-fixed-chrome-card").insertAdjacentHTML("beforeend", '<input type="checkbox" name="layout[header][settings][show_cart_badge]" checked><select name="layout[header][settings][cart_badge_shape]"><option value="circle">Circle</option><option value="pill" selected>Pill</option></select><input name="layout[header][settings][cart_badge_size]" value="22"><input name="layout[header][settings][cart_badge_background]" value="#C84F6A"><input name="layout[header][settings][cart_badge_text_color]" value="#FFF4E8">');
  window.eval(readAsset("chrome-layout.js"));
  window.document.dispatchEvent(new window.Event("DOMContentLoaded"));
  const card = window.document.querySelector(".mobishop-fixed-chrome-card");
  click(window, card.querySelector('[data-header-preset="actions"]'));
  const presetLayout = JSON.parse(card.querySelector(".mobishop-chrome-layout-json").value);
  assert.deepEqual(presetLayout.rows[0].columns.map((column) => column.items), [["menu", "search"], ["logo"], ["account", "cart"]], "Choosing Action rich must replace the header layout immediately.");
  assert.equal(card.querySelector('[data-header-preset="actions"]').getAttribute("aria-pressed"), "true", "The chosen Header preset must have a clear selected state.");
  const layoutInput = card.querySelector(".mobishop-chrome-layout-json");
  layoutInput.value = layout;
  card.querySelector(".mobishop-chrome-composer").dispatchEvent(new window.Event("mobishop:chrome-layout-replaced"));
  card.insertAdjacentHTML("beforeend", '<input name="layout[header][settings][margin_top]" value="7"><input name="layout[header][settings][margin_bottom]" value="9">');
	card.insertAdjacentHTML("beforeend", '<input name="layout[header][settings][space_up]" value="4"><input name="layout[header][settings][space_down]" value="6">');
  const preview = window.MobiShopChromePreview.renderHeader(card, "Home");
  assert.match(preview, /mobishop-app-icon--cart-basket/, "The selected cart design must render immediately in preview.");
	assert.match(preview, /mobishop-app-icon--material[^>]*>&#xf37e;<\/span>/, "The selected cart design must use Flutter's shopping_basket_outlined glyph.");
	assert.match(preview, /mobishop-app-icon-badge[^>]+min-width:22px[^>]+border-radius:11px[^>]+background:#C84F6A[^>]+color:#FFF4E8/, "Cart count shape, size and colors must render immediately in preview.");
	assert.match(preview, /is-circle[^>]+border:1px solid #123456/, "Header icon style must visibly affect the live preview.");
	assert.match(preview, /mobishop-app-header-brand[\s\S]*Kids/, "The subtitle must render with the logo instead of occupying a separate row item.");
	window.document.querySelector('[data-icon-value="bag"]').dispatchEvent(new window.MouseEvent("click", { bubbles: true }));
	assert.match(window.MobiShopChromePreview.renderHeader(card, "Home"), /mobishop-app-icon--cart-bag/, "Icon image buttons outside the composer must update the preview immediately.");
	window.document.querySelector('[data-item-section="support"] [data-icon-value="chat"]').dispatchEvent(new window.MouseEvent("click", { bubbles: true }));
	assert.equal(window.document.querySelector('[name$="[support_icon_variant]"]').value, "chat", "Icon choices inside their own item settings section must remain clickable.");
  assert.match(preview, /grid-template-columns:minmax\(0,100fr\)/, "A one-column row must span the header without overflowing when row gaps are present.");
  assert.match(preview, /width:100%/, "Search width must be applied instantly as a percentage.");
	assert.match(preview, /--row-gap:4px/, "The real gap between header rows must be reflected without browser-only scaling.");
	assert.match(preview, /padding:0px 16px!important/, "Zero vertical padding must be reflected immediately instead of falling back to the default.");
	assert.match(preview, /margin:7px 0px 9px/, "Header space above and below must update the preview.");
	assert.match(preview, /padding-top:4px!important;padding-bottom:6px!important/, "Header Section Layout spacing must update the preview.");
	const searchWidth = card.querySelector('[name$="[search_width_percent]"]');
	searchWidth.value = "150";
	assert.match(window.MobiShopChromePreview.renderHeader(card, "Home"), /width:100%/, "Search width must clamp to the full available row instead of silently overflowing.");
  assert.equal(window.document.querySelectorAll(".mobishop-chrome-row").length, 2, "Home header must support two draggable rows.");
	const addRow = window.document.querySelector(".mobishop-chrome-row:last-child .mobishop-chrome-row-toolbar .mobishop-chrome-add-row");
	assert.ok(addRow, "Add row must render inside the final row toolbar instead of below the row.");
	addRow.dispatchEvent(new window.MouseEvent("click", { bubbles: true }));
	assert.equal(window.document.querySelectorAll(".mobishop-chrome-row").length, 3, "Add row must add a third row when clicked.");
	assert.equal(window.document.querySelectorAll(".mobishop-chrome-layout > .mobishop-chrome-add-row").length, 0, "Add row must never recreate the old space below the rows.");
	assert.match(readAsset("chrome-layout.css"), /\.mobishop-chrome-row-toolbar \.mobishop-chrome-add-row\s*\{[^}]*margin:\s*0 0 0 auto!important/, "Add row must stay inside the row toolbar and align to its far right edge.");
	assert.match(readAsset("chrome-layout.css"), /mobishop-page-text-control \.button\s*\{[^}]*height:34px;[^}]*min-height:34px/, "Use logo text must match the standard logo field height.");
	assert.match(readAsset("chrome-layout.css"), /mobishop-page-media \.button\s*\{[^}]*height:34px;[^}]*min-height:34px/, "Choose image must match the standard logo field height.");
	assert.doesNotMatch(fs.readFileSync(path.join(pluginRoot, "admin", "pages", "category-builder.php"), "utf8"), /type="range"/, "Every draggable Category slider must be replaced by a direct numeric value field.");
	assert.match(readAsset("chrome-layout.css"), /data-setting="horizontal_padding"\]\s*\{\s*grid-column:3;\s*grid-row:1;\s*\}[\s\S]*data-setting="height"\]\s*\{\s*grid-column:1;\s*grid-row:1;/, "Footer General Settings must start with Height in the physical right column.");
	assert.match(readAsset("chrome-layout.css"), /data-setting="show_labels"\]\s*\{\s*grid-column:3;\s*grid-row:6;\s*\}[\s\S]*data-setting="hide_on_scroll"\]\s*\{\s*grid-column:1;\s*grid-row:6;/, "Footer General Settings toggles must start from the physical right in the final row.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-card\s*\{[^}]*grid-template-columns:22px 48px minmax\(180px,1fr\) minmax\(124px,148px\) minmax\(148px,176px\) 82px 40px;[^}]*width:100%!important;[^}]*max-width:100%;[^}]*box-sizing:border-box;/, "Every desktop Category card must remain compact and keep all seven action columns inside its border.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-image-actions\s*\{[^}]*grid-column:4 \/ 6;[^}]*grid-row:1;[^}]*grid-template-columns:minmax\(124px,148px\) minmax\(148px,176px\)/, "Every Category card must keep both image buttons in fixed columns on the main row.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-expand-placeholder\s*\{\s*grid-column:7;\s*grid-row:1;/, "Leaf Category cards must reserve the same final action column as expandable cards.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-image-actions \.button\s*\{[^}]*white-space:normal;[^}]*overflow-wrap:anywhere;/, "Long Category button labels must wrap inside their own button without overlap.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-image-button\.is-active[^}]*background:#2f806e!important;[^}]*color:#fff!important;/, "Change image must keep the same green color on every Category card regardless of image source.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-image-clear\.is-active[^}]*background:#fff!important;[^}]*color:#236b59!important;/, "Use WooCommerce image must keep the same outline color on every Category card regardless of image source.");
	assert.match(fs.readFileSync(path.join(pluginRoot, "admin", "pages", "category-builder.php"), "utf8"), /mobishop-category-items[\s\S]{0,300}data-navigation-mode[\s\S]{0,300}data-category-layout=/, "The server-rendered Categories & Subcategories section must receive the saved layout before JavaScript boots.");
	assert.match(readAsset("category-builder.css"), /data-category-layout="visual_grid"[\s\S]*grid-template-columns:repeat\(var\(--category-editor-columns,2\),minmax\(0,1fr\)\)/, "Grid layout choices must immediately reshape the Categories & Subcategories editor.");
	assert.match(readAsset("category-builder.css"), /data-category-layout="circular_grid"[\s\S]*mobishop-category-image\s*\{\s*border-radius:50%!important;/, "Circular Grid must immediately use circular artwork in the Categories & Subcategories editor.");
	assert.match(readAsset("category-builder.css"), /mobishop-category-image-actions\s*\{[\s\S]*grid-column:1 \/ -1;[\s\S]*grid-template-columns:repeat\(2,minmax\(0,1fr\)\)/, "Grid editor cards must keep both image actions on a dedicated non-overlapping row.");
	const automaticWidth = window.document.querySelector('.mobishop-column-width[data-row="0"][data-column="1"]');
	const untouchedWidth = window.document.querySelector('.mobishop-column-width[data-row="0"][data-column="0"]');
	automaticWidth.value = "";
	automaticWidth.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.equal(automaticWidth.value, "", "An emptied width must remain Automatic until the user clicks or focuses that field.");
	assert.equal(untouchedWidth.value, "25", "Automatic width must not adjust any sibling column before the field is selected.");
	automaticWidth.dispatchEvent(new window.Event("focusin", { bubbles: true }));
	assert.equal(automaticWidth.value, "50", "Selecting an Automatic width must fill only that field with the exact remainder to 100%.");
	assert.match(window.document.querySelector(".mobishop-row-total").textContent, /100/, "The selected Automatic width must complete the row total to 100%.");
	const columnCount = window.document.querySelector(".mobishop-row-column-count");
	columnCount.value = "6";
	columnCount.dispatchEvent(new window.Event("change", { bubbles: true }));
	const savedLayout = JSON.parse(window.document.querySelector(".mobishop-chrome-layout-json").value);
	assert.equal(savedLayout.rows[0].columns.length, 6, "Every row must independently support up to six columns.");
	assert.equal(Math.round(savedLayout.rows[0].columns.reduce((total, column) => total + column.width, 0)), 100, "Automatically generated column widths must total 100%.");
	const firstWidth = window.document.querySelector('.mobishop-column-width[data-row="0"][data-column="0"]');
	firstWidth.value = "40";
	firstWidth.dispatchEvent(new window.Event("input", { bubbles: true }));
	assert.match(window.document.querySelector(".mobishop-chrome-row-grid").style.gridTemplateColumns, /minmax\(0, ?40fr\)/, "Column ratios must remain inside the row width instead of adding gaps beyond 100%.");
	assert.match(window.document.querySelector(".mobishop-row-total").textContent, /123\.3/, "Edited column percentages must update the row total instantly.");
	assert.equal(window.document.querySelector(".mobishop-chrome-composer").classList.contains("has-invalid-layout"), true, "A row whose columns do not total 100% must be visibly invalid.");
  assert.equal(window.document.querySelector('[data-item-section="support"]').hidden, true, "Only settings for placed items must be visible.");
  assert.equal(window.document.querySelector('[data-item-section="cart"]').hidden, false, "Placed item settings must be visible.");
	const transfer = { value: "", setData(type, value) { this.value = value; }, getData() { return this.value; } };
	const activeCart = window.document.querySelector('.mobishop-chrome-zone [data-item="cart"]');
	const dragStart = new window.Event("dragstart", { bubbles: true, cancelable: true });
	Object.defineProperty(dragStart, "dataTransfer", { value: transfer });
	activeCart.dispatchEvent(dragStart);
	const dropOutside = new window.Event("drop", { bubbles: true, cancelable: true });
	Object.defineProperty(dropOutside, "dataTransfer", { value: transfer });
	window.document.querySelector(".mobishop-chrome-palette").dispatchEvent(dropOutside);
	assert.equal(window.document.querySelector('[data-item-section="cart"]').hidden, true, "Dragging an item back to Available items must remove it from the row and hide its settings.");
  console.log("Header/Footer composer: rows, conditional sections and icon designs passed.");
}

function runDynamicChromeComposerBootTest() {
  const layout = JSON.stringify({
    rows: [
      {
        columns: [
          { width: 50, align: "left", items: ["logo"] },
          { width: 50, align: "right", items: ["cart"] },
        ],
      },
    ],
  });
  const card = `<section class="mobishop-fixed-chrome-card" data-element="header" data-chrome-part="header">
    <div class="mobishop-chrome-composer" data-part="header" data-page="home">
      <input class="mobishop-chrome-layout-json" name="layout[header][settings][layout_json]" value='${layout}'>
      <div class="mobishop-chrome-layout"></div>
      <div class="mobishop-chrome-palette"><div class="mobishop-chrome-palette__items">
        <button class="mobishop-chrome-item" data-item="logo">Logo</button>
        <button class="mobishop-chrome-item" data-item="cart">Cart</button>
      </div></div>
      <button type="button" class="mobishop-chrome-reset"></button>
    </div>
  </section>`;
  const dom = new JSDOM("<!doctype html><html><body><main id=\"dynamic-content\"></main></body></html>", {
    runScripts: "outside-only",
    url: "https://example.com/wp-admin/admin.php?page=mobishop&view=home",
  });
  const { window } = dom;
  window.eval(readAsset("chrome-layout.js"));
  window.document.dispatchEvent(new window.Event("DOMContentLoaded"));
  window.document.getElementById("dynamic-content").innerHTML = card;
  window.document.dispatchEvent(new window.CustomEvent("mobishop:cms-page-ready"));

  assert.equal(
    window.document.querySelectorAll(".mobishop-chrome-row").length,
    1,
    "Rows must initialize after the persistent CMS shell injects a Builder page.",
  );
  assert.equal(
    window.document.querySelector(".mobishop-row-column-count").value,
    "2",
    "The dynamically initialized Header must preserve its saved column count.",
  );

  window.document.dispatchEvent(new window.CustomEvent("mobishop:cms-page-ready"));
  click(window, window.document.querySelector(".mobishop-chrome-add-row"));
  assert.equal(
    window.document.querySelectorAll(".mobishop-chrome-row").length,
    2,
    "Repeated shell-ready events must not bind duplicate Header controls.",
  );
  console.log("Dynamic Header/Footer composer boot: persistent shell navigation passed.");
}

function runCollapsedHeaderToggleTest() {
  const regular = JSON.stringify({ rows: [{ columns: [{ width: 84, align: "left", items: ["logo"] }, { width: 16, align: "right", items: ["cart"] }] }, { columns: [{ width: 100, align: "left", items: ["search_bar"] }] }] });
  const collapsed = JSON.stringify({ rows: [{ columns: [{ width: 84, align: "left", items: ["search_bar"] }, { width: 16, align: "right", items: ["cart"] }] }] });
  const collapsedRows = JSON.stringify({ rows: [{ columns: [{ width: 84, align: "left", items: ["logo"] }, { width: 16, align: "right", items: ["cart"] }] }, { columns: [{ width: 100, align: "left", items: ["search_bar"] }] }] });
  const markup = `<!doctype html><html><body><form><section class="mobishop-fixed-chrome-card" data-chrome-part="header">
    <input type="checkbox" name="layout[header][enabled]" value="1" checked>
    <input type="hidden" name="layout[header][settings][collapse_on_scroll]" value="0">
    <input type="checkbox" class="mobishop-collapsed-header-enabled" name="layout[header][settings][collapse_on_scroll]" value="1">
    <input name="layout[header][settings][layout_json]" value='${regular}'>
    <input name="layout[header][settings][compact_layout_json]" value='${collapsed}'>
    <input name="layout[header][settings][title]" value="Products">
    <input name="layout[header][settings][height]" value="64">
    <input name="layout[header][settings][row_1_height]" value="48">
    <input name="layout[header][settings][row_2_height]" value="48">
    <input name="layout[header][settings][row_gap]" value="0">
    <input name="layout[header][settings][vertical_padding]" value="0">
    <input name="layout[header][settings][compact_height]" value="56">
    <input name="layout[header][settings][background_color]" value="#FFFFFF">
    <input name="layout[header][settings][compact_background_color]" value="#F4F5F5">
    <select class="mobishop-collapse-transition" name="layout[header][settings][collapse_transition]"><option value="fade_slide" selected>Fade + slide</option><option value="smooth_compact">Wide search</option></select>
    <input name="layout[header][settings][compact_search_width_percent]" value="84">
    <select name="layout[header][settings][collapse_speed]"><option value="slow" selected>Slow</option></select>
	<div class="mobishop-chrome-composer--collapsed"><div class="mobishop-chrome-layout"></div><div class="mobishop-chrome-palette"></div><button class="mobishop-chrome-reset"></button></div>
    <div class="mobishop-compact-search-transition"></div>
    <section class="mobishop-collapsed-header-settings"></section>
  </section></form></body></html>`;
  const dom = new JSDOM(markup, { runScripts: "outside-only" });
  const { window } = dom;
  window.eval(readAsset("chrome-layout.js"));
  const card = window.document.querySelector(".mobishop-fixed-chrome-card");
  const toggle = card.querySelector(".mobishop-collapsed-header-enabled");
	window.document.dispatchEvent(new window.Event("DOMContentLoaded"));
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").hidden, false, "The Collapsed Header card and its Off toggle must remain visible while disabled.");
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").classList.contains("is-disabled"), true, "The persistent Collapsed Header card must gray out while Off.");
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed .mobishop-chrome-layout").hidden, false, "The collapsed Row layout must remain visible inside the gray card while Off.");
	assert.equal(card.querySelector(".mobishop-collapsed-header-settings").hidden, true, "Collapsed settings must be hidden while collapsed header is Off.");

  const regularPreview = window.MobiShopChromePreview.renderHeader(card, "Products");
  assert.doesNotMatch(regularPreview, /is-collapsed/, "Off must preview the regular header.");
	assert.match(regularPreview, /height:96px/, "A multi-row regular header must calculate its height from the two independent row heights.");
	assert.match(regularPreview, /padding:0px 16px/, "Vertical padding must update the preview exactly.");
	assert.match(regularPreview, /--row-gap:0px/, "Setting row spacing to zero must remove the preview gap.");
  toggle.checked = true;
	toggle.dispatchEvent(new window.Event("change", { bubbles: true }));
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").hidden, false, "The persistent Collapsed Header card must remain visible when On.");
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").classList.contains("is-disabled"), false, "The Collapsed Header card must leave its gray disabled state when On.");
	assert.equal(card.querySelector(".mobishop-collapsed-header-settings").hidden, false, "Collapsed settings must appear when collapsed header is On.");
	  assert.doesNotMatch(window.MobiShopChromePreview.renderHeader(card, "Products"), /is-collapsed/, "On must still show the real regular header while the preview is at the top.");
	  const collapsedPreview = window.MobiShopChromePreview.renderHeader(card, "Products", { collapsed: true });
	  assert.match(collapsedPreview, /is-collapsed/, "Scrolling the preview must show the collapsed header.");
  assert.match(collapsedPreview, /height:56px/, "A single-row collapsed header must use the exact configured value.");
  assert.match(collapsedPreview, /mobishop-app-header-item--cart/, "The saved compact layout must drive the collapsed preview.");
  assert.match(collapsedPreview, /is-transition-fade_slide/, "The selected collapsed transition must drive the preview.");
	  assert.match(collapsedPreview, /--collapse-duration:420ms/, "The selected transition speed must drive the preview.");
	  const compactInput = card.querySelector('[name$="[compact_layout_json]"]');
	  compactInput.value = collapsedRows;
	  const multiRowPreview = window.MobiShopChromePreview.renderHeader(card, "Products", { collapsed: true });
	  assert.match(multiRowPreview, /height:96px/, "A multi-row collapsed header must grow to show every configured row.");
	  assert.match(multiRowPreview, /mobishop-app-header-brand/, "The first saved compact row must drive the collapsed preview.");
	  assert.match(multiRowPreview, /mobishop-app-search/, "The second saved compact row must drive the collapsed preview.");
	  compactInput.value = collapsed;
	  card.querySelector('[name$="[collapse_transition]"]').value = "smooth_compact";
	  card.querySelector('[name$="[collapse_transition]"]').dispatchEvent(new window.Event("change", { bubbles: true }));
	  assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").hidden, false, "Every transition must keep the draggable collapsed-header Rows editor visible.");
	  const halfwayPreview = window.MobiShopChromePreview.renderHeader(card, "Products", { collapseProgress: 0.5 });
	  assert.equal((halfwayPreview.match(/class="mobishop-app-search"/g) || []).length, 1, "PatPat-style preview must move and resize the same Search instead of replacing it with a second Search.");
	  assert.match(halfwayPreview, /mobishop-app-header-morphing-search/, "The single Search must use the morphing layer.");
	  assert.match(halfwayPreview, /mobishop-app-header-fixed-actions[\s\S]*mobishop-app-header-item--cart/, "The cart/orders action must remain in one fixed layer throughout the transition.");
	  assert.match(halfwayPreview, /height:76px/, "PatPat-style collapse must shrink the calculated multi-row header continuously with the Search.");
	  assert.match(halfwayPreview, /margin:0px 0px 0px/, "PatPat-style collapse must not move the header card sideways during the movement.");
	  const previewHost = window.document.createElement("div");
	  previewHost.innerHTML = window.MobiShopChromePreview.renderHeader(card, "Products", { collapseProgress: 0 });
	  const movingHeader = previewHost.querySelector(".mobishop-app-header");
	  [0.25, 0.5, 0.75].forEach((progress) => {
	    window.MobiShopChromePreview.updateHeaderProgress(movingHeader, progress);
	    assert.equal(movingHeader.style.height, `${96 - (40 * progress)}px`, `Header height must shrink continuously at ${progress * 100}% scroll.`);
	    assert.equal(movingHeader.querySelector(".mobishop-app-header-transition-layer--regular").style.opacity, String(1 - progress), `The logo must fade out with the real ${progress * 100}% scroll ratio.`);
	    assert.equal(movingHeader.querySelector(".mobishop-app-header-morphing-search").style.top, `${52 * (1 - progress)}px`, `The same Search must move progressively at ${progress * 100}% scroll.`);
	    assert.equal(movingHeader.querySelector(".mobishop-app-header-morphing-search").style.width, `${100 - (16 * progress)}%`, `The same Search must shrink progressively to the configured 84% at ${progress * 100}% scroll.`);
	    assert.equal(movingHeader.querySelectorAll(".mobishop-app-header-fixed-actions .mobishop-app-header-item--cart").length, 1, "The fixed cart action must never be duplicated.");
	  });
	  assert.match(readAsset("chrome-layout.css"), /is-transition-smooth_compact \.mobishop-app-header-transition-layer,[\s\S]*transition:opacity var\(--collapse-duration,260ms\) linear,transform var\(--collapse-duration,260ms\)/, "Smooth compact search and logo movement must use the configured transition duration rather than jump instantly.");
  assert.deepEqual(Array.from(new window.FormData(window.document.querySelector("form")).getAll(toggle.name)), ["0", "1"], "On must be included in the submitted form data.");
  toggle.checked = false;
	toggle.dispatchEvent(new window.Event("change", { bubbles: true }));
  assert.deepEqual(Array.from(new window.FormData(window.document.querySelector("form")).getAll(toggle.name)), ["0"], "Off must submit an explicit zero value.");
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").hidden, false, "Turning the feature Off must keep its Rows visible for review.");
	assert.equal(card.querySelector(".mobishop-chrome-composer--collapsed").classList.contains("is-disabled"), true, "Turning the feature Off must gray out the Rows editor without replacing it.");
	assert.equal(new window.FormData(window.document.querySelector("form")).get('layout[header][settings][compact_layout_json]'), collapsed, "Turning Off must preserve the complete collapsed layout so it returns unchanged when enabled again.");
	  console.log("Collapsed header: persistent On/Off toggle and scroll-accurate preview passed.");
}

function runFooterPreviewControlsTest() {
	  const markup = `<!doctype html><html><body><section class="mobishop-fixed-chrome-card" data-page="category"><input type="checkbox" name="layout[footer][enabled]" checked><input name="layout[footer][settings][layout_json]" value='{"rows":[{"columns":[{"width":25,"items":["home"]},{"width":25,"items":["categories"]},{"width":25,"items":["wishlist"]},{"width":25,"items":["account","share"]}]}]}'><input name="layout[footer][settings][height]" value="72"><input name="layout[footer][settings][side_spacing_percent]" value="5"><input name="layout[footer][settings][icon_size]" value="26"><input name="layout[footer][settings][label_size]" value="11"><input name="layout[footer][settings][icon_label_gap]" value="4"><input name="layout[footer][settings][active_color]" value="#1F6F61"><input name="layout[footer][settings][inactive_color]" value="#6B7280"><input name="layout[footer][settings][background_color]" value="#FFFFFF"><input name="layout[footer][settings][border_color]" value="#ABCDEF"><input name="layout[footer][settings][border_width]" value="3"><input name="layout[footer][settings][top_radius]" value="12"><select name="layout[footer][settings][shadow]"><option value="strong" selected>Strong</option></select><input type="checkbox" name="layout[footer][settings][show_labels]" checked><select name="layout[footer][settings][home_icon_variant]"><option value="filled" selected>Filled</option></select><select name="layout[footer][settings][wishlist_icon_style]"><option value="filled" selected>Filled</option></select><input name="layout[footer][settings][wishlist_icon_size]" value="30"></section></body></html>`;
  const dom = new JSDOM(markup, { runScripts: "outside-only" });
  const { window } = dom;
  window.eval(readAsset("chrome-layout.js"));
	const footerCard = window.document.querySelector("section");
	footerCard.insertAdjacentHTML("beforeend", '<input name="layout[footer][settings][margin_top]" value="6"><input name="layout[footer][settings][margin_bottom]" value="8">');
	footerCard.insertAdjacentHTML("beforeend", '<input name="layout[footer][settings][space_up]" value="5"><input name="layout[footer][settings][space_down]" value="7">');
  const preview = window.MobiShopChromePreview.renderFooter(footerCard);
  assert.match(preview, /padding:0 5%/, "Footer outside spacing must use the saved percentage on both sides.");
  assert.match(preview, /mobishop-app-icon--home-filled/, "Footer icon design must match the selected visual option.");
	  assert.match(preview, />الرئيسية</, "Footer labels must match the Arabic Flutter footer.");
	assert.match(preview, /border-top:3px solid #ABCDEF/, "Footer border controls must update preview instantly.");
	assert.match(preview, /border-radius:12px/, "Footer corner radius must update preview without browser-only scaling.");
	assert.match(preview, /0 4px 12px/, "Footer shadow must update preview instantly.");
	assert.match(preview, /mobishop-app-footer-item--wishlist is-filled/, "Footer icon style must be applied to the preview.");
	assert.match(preview, /mobishop-app-footer-item--share/, "Every page preview must render every footer function placed by the merchant.");
	assert.doesNotMatch(preview, /--item-icon-size:30px/, "Per-icon sizes must no longer move one footer icon out of alignment.");
	assert.match(preview, /--item-icon-size:26px/, "Every footer icon must use the same shared size.");
	assert.match(preview, /--label-gap:4px/, "The Category footer must preview its own icon and label spacing.");
	assert.match(preview, /margin:6px 0 8px/, "Footer space above and below must update the preview.");
	assert.match(preview, /padding-top:5px!important;padding-bottom:7px!important/, "Footer Section Layout spacing must update the preview.");
	footerCard.dataset.page = "home";
	const homePreview = window.MobiShopChromePreview.renderFooter(footerCard, { page: "home" });
	assert.match(homePreview, /--label-gap:4px/, "Every page footer must preview its own icon and label spacing instead of the Category value.");
	  console.log("Footer preview: equal items, side spacing, labels and icon designs passed.");
}

function runProductFooterButtonPreviewTest() {
	const markup = `<!doctype html><html><body><section class="mobishop-fixed-chrome-card" data-page="product">
		<input type="checkbox" name="layout[footer][enabled]" checked>
		<input name="layout[footer][settings][layout_json]" value='{"rows":[{"columns":[{"width":30,"items":["share","like"]},{"width":70,"items":["add_to_cart"]}]}]}'>
		<input name="layout[footer][settings][button_width_percent]" value="60">
		<input name="layout[footer][settings][button_height]" value="48">
		<select name="layout[footer][settings][button_style]"><option value="outline" selected>Outline</option></select>
		<select name="layout[footer][settings][button_shape]"><option value="pill" selected>Pill</option></select>
		<input name="layout[footer][settings][button_color]" value="#112233">
		<input name="layout[footer][settings][button_text_color]" value="#445566">
		<input name="layout[footer][settings][button_border_color]" value="#778899">
		<input name="layout[footer][settings][button_border_width]" value="2">
		<input name="layout[footer][settings][add_to_cart_label]" value="Add to bag">
		<input type="checkbox" name="layout[footer][settings][show_labels]" checked>
	</section></body></html>`;
	const dom = new JSDOM(markup, { runScripts: "outside-only" });
	const { window } = dom;
	window.eval(readAsset("chrome-layout.js"));
	const preview = window.MobiShopChromePreview.renderFooter(window.document.querySelector("section"), { page: "product" });
	assert.match(preview, /grid-template-columns:minmax\(0,15fr\) minmax\(0,15fr\) minmax\(0,70fr\)/, "Composer column widths must remain intact and split a shared icon column evenly.");
	assert.match(preview, /mobishop-app-footer-add is-outline/, "The selected button style must render in the preview.");
	assert.match(preview, /width:85\.71428571428571%;height:48px/, "A 60% button must be centered inside its wider 70% composer column.");
	assert.match(preview, /background:transparent/, "Outline buttons must preview with a transparent fill.");
	assert.match(preview, /border:2px solid #778899/, "Button border controls must render immediately.");
	assert.match(preview, /border-radius:24px/, "Pill shape must derive its radius from the configured height.");
	window.document.querySelector('[name$="[button_height]"]').value = "80";
	const tallPreview = window.MobiShopChromePreview.renderFooter(window.document.querySelector("section"), { page: "product" });
	assert.match(tallPreview, /style="height:80px;/, "A taller product button must grow the footer instead of being clipped by the shared footer height.");
	console.log("Product footer preview: width, height, style and shape controls passed.");
}

function runChromeCopyPasteAndLogoMediaTest() {
	const sourceLayout = JSON.stringify({ rows: [{ columns: [{ width: 100, align: "center", items: ["title"] }] }] });
	const destinationLayout = JSON.stringify({ rows: [{ columns: [{ width: 100, align: "center", items: ["cart"] }] }] });
	function card(id, enabled, layout, title) {
		return `<section id="${id}" class="mobishop-fixed-chrome-card" data-chrome-part="header">
			<input type="checkbox" name="${id}[enabled]" ${enabled ? "checked" : ""}>
			<button type="button" data-chrome-copy>Copy</button><button type="button" data-chrome-paste>Paste</button><span class="mobishop-chrome-transfer-status"></span>
			<div class="mobishop-chrome-composer" data-part="header" data-page="catalog">
				<input class="mobishop-chrome-layout-json" name="${id}[settings][layout_json]" value='${layout}'>
				<div class="mobishop-chrome-layout"></div>
				<div class="mobishop-chrome-palette"><div class="mobishop-chrome-palette__items"><button class="mobishop-chrome-item" data-item="title">Title</button><button class="mobishop-chrome-item" data-item="cart">Cart</button></div></div>
				<button type="button" class="mobishop-chrome-reset">Reset</button>
			</div>
			<input name="${id}[settings][title]" value="${title}">
			<input name="${id}[settings][logo_text]" value="${id} logo">
			<div class="mobishop-page-field mobishop-page-field--image"><div class="mobishop-page-media"><input class="mobishop-page-media-url" name="${id}[settings][logo_url]" value="https://example.com/${id}.png"><button type="button" class="mobishop-page-media-choose">Choose image</button><button type="button" class="mobishop-page-media-clear">Use logo text</button></div><img class="mobishop-page-media-preview" src="https://example.com/${id}.png"></div>
		</section>`;
	}
	const dom = new JSDOM(`<!doctype html><html><body>${card("source", true, sourceLayout, "Copied title")}${card("destination", false, destinationLayout, "Old title")}</body></html>`, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
	const { window } = dom;
	window.wp = {
		media() {
			let select = () => {};
			return {
				on(event, callback) { if (event === "select") select = callback; },
				open() { select(); },
				state() { return { get() { return { first() { return { toJSON() { return { url: "https://example.com/new-logo.png" }; } }; } }; } }; },
			};
		},
	};
	window.eval(readAsset("chrome-layout.js"));
	window.document.dispatchEvent(new window.Event("DOMContentLoaded"));
	const source = window.document.getElementById("source");
	const destination = window.document.getElementById("destination");
	click(window, source.querySelector("[data-chrome-copy]"));
	click(window, destination.querySelector("[data-chrome-paste]"));
	assert.equal(destination.querySelector('[name$="[enabled]"]').checked, true, "Paste must copy the fixed card On/Off state.");
	assert.equal(destination.querySelector('[name$="[title]"]').value, "Copied title", "Paste must copy settings between page cards.");
	assert.deepEqual(JSON.parse(destination.querySelector(".mobishop-chrome-layout-json").value), JSON.parse(sourceLayout), "Paste must copy the exact header/footer layout.");
	assert.ok(destination.querySelector('.mobishop-chrome-zone [data-item="title"]'), "The pasted layout must redraw the composer immediately.");
	assert.equal(destination.querySelector(".mobishop-chrome-transfer-status").textContent, "Settings pasted", "Paste must show clear feedback.");
	click(window, destination.querySelector(".mobishop-page-media-choose"));
	assert.equal(destination.querySelector(".mobishop-page-media-url").value, "https://example.com/new-logo.png", "Choose image must update the logo URL on every builder page.");
	assert.equal(destination.querySelector(".mobishop-page-media-preview").src, "https://example.com/new-logo.png", "Choose image must update the visible logo preview.");
	click(window, destination.querySelector(".mobishop-page-media-clear"));
	assert.equal(destination.querySelector(".mobishop-page-media-url").value, "", "Use logo text must clear the selected image.");
	assert.equal(destination.querySelector(".mobishop-page-media-preview").hidden, true, "Switching to logo text must hide the old image preview.");
	console.log("Header/Footer transfer and shared logo media picker passed.");
}

function runUnsavedChangesDialogTest() {
	const adminTheme = readAsset("admin-theme.css");
	const pageBuilderTheme = readAsset("page-builder.css");
	assert.match(adminTheme, /--mobishop-admin-button-radius:\s*10px/, "CMS buttons must be square or rectangular with lightly rounded corners, never pills.");
	assert.match(pageBuilderTheme, /data-mobishop-unsaved-save[^}]+background:#2f806e!important/, "The unsaved Save action must use MobiShop green.");
	assert.match(pageBuilderTheme, /mobishop-unsaved-modal__icon[^}]+background:#e7f5f1[^}]+color:#2f806e/, "The unsaved dialog icon must use the MobiShop palette.");
	const markup = `<!doctype html><html><body><a id="leave" href="/wp-admin/admin.php?page=other">Leave</a><form class="mobishop-page-editor"><input id="title" name="layout[title]" value="Before"><button type="submit">Save</button></form></body></html>`;
	const dom = new JSDOM(markup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php?page=builder" });
	const { window } = dom;
	const form = window.document.querySelector("form");
	let submitted = false;
	form.reportValidity = () => true;
	form.requestSubmit = () => {
		submitted = true;
		form.dispatchEvent(new window.Event("submit", { bubbles: true, cancelable: true }));
	};
	window.eval(readAsset("unsaved-changes.js"));
	const title = window.document.getElementById("title");
	title.value = "After";
	title.dispatchEvent(new window.Event("input", { bubbles: true }));
	click(window, window.document.getElementById("leave"));
	const modal = window.document.querySelector(".mobishop-unsaved-modal");
	assert.equal(modal.hidden, false, "Internal navigation with edits must open the centered custom dialog.");
	assert.match(modal.textContent, /Save Changes/);
	assert.match(modal.textContent, /Discard Changes/);
	assert.match(modal.textContent, /Cancel/);
	click(window, modal.querySelector(".mobishop-unsaved-modal__actions [data-mobishop-unsaved-cancel]"));
	assert.equal(modal.hidden, true, "Cancel must close the dialog and keep the builder open.");
	window.document.dispatchEvent(new window.KeyboardEvent("keydown", { key: "r", ctrlKey: true, bubbles: true, cancelable: true }));
	assert.equal(modal.hidden, false, "Keyboard refresh must use the same custom decision dialog.");
	click(window, modal.querySelector("[data-mobishop-unsaved-save]"));
	assert.equal(submitted, true, "Save Changes must submit the current builder form.");
	assert.equal(form.querySelector('[name="mobishop_redirect_to"]').value, window.location.href, "Save before refresh must return to the same builder URL.");
	console.log("Unsaved changes: centered Save, Discard and Cancel decision dialog passed.");
}

function runCommercePreviewTest() {
  const relatedMarkup = `<!doctype html><html><body><div id="mobishop-commerce-preview" data-preview-kind="related"></div><form class="mobishop-commerce-preview-form">
    <input type="hidden" name="suggestions[enabled]" value="0"><input type="checkbox" name="suggestions[enabled]" value="1" checked>
    <input name="suggestions[title]" value="You may also need"><input name="suggestions[columns]" value="2"><input name="suggestions[limit]" value="2">
    <input name="suggestions[card_radius]" value="14"><input name="suggestions[image_ratio]" value="1"><input name="suggestions[button_label]" value="Add">
    <input type="checkbox" name="suggestions[show_price]" checked><input type="checkbox" name="suggestions[show_rating]">
    <input name="suggestions[button_color]" value="#2F806E"><input name="suggestions[button_text_color]" value="#FFFFFF">
  </form></body></html>`;
  const relatedDom = new JSDOM(relatedMarkup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const relatedWindow = relatedDom.window;
  relatedWindow.requestAnimationFrame = (callback) => callback();
  relatedWindow.mobishopCommercePreview = { products: [{ name: "Pink Set", price: "450 EGP", image_url: "https://example.com/pink.jpg" }, { name: "Blue Set", price: "390 EGP", image_url: "https://example.com/blue.jpg" }] };
  relatedWindow.eval(readAsset("commerce-preview.js"));
  relatedWindow.document.dispatchEvent(new relatedWindow.Event("DOMContentLoaded"));
  assert.equal(relatedWindow.document.querySelectorAll(".mobishop-commerce-card").length, 2, "Related-product previews must keep real WooCommerce product cards.");
  assert.match(relatedWindow.document.getElementById("mobishop-commerce-preview").textContent, /Pink Set/, "Related-product previews must show real product content.");
  const title = relatedWindow.document.querySelector('[name="suggestions[title]"]');
  title.value = "Complete your order";
  title.dispatchEvent(new relatedWindow.Event("input", { bubbles: true }));
  assert.match(relatedWindow.document.getElementById("mobishop-commerce-preview").textContent, /Complete your order/, "Related-product previews must update during input without saving.");

  const checkoutMarkup = `<!doctype html><html><body><div id="mobishop-commerce-preview" data-preview-kind="checkout"></div><form class="mobishop-commerce-preview-form">
    <input type="radio" name="checkout_design" value="classic" checked>
    <input type="radio" name="checkout_design" value="summary_first">
    <input type="radio" name="checkout_design" value="compact">
    <input type="hidden" name="checkout[enabled]" value="0"><input type="checkbox" name="checkout[enabled]" value="1" checked>
    <section data-checkout-field>
      <input type="hidden" name="checkout[fields][0][enabled]" value="0"><input type="checkbox" name="checkout[fields][0][enabled]" value="1" checked>
      <input name="checkout[fields][0][label]" value="Phone"><input name="checkout[fields][0][placeholder]" value="Your phone">
      <select name="checkout[fields][0][group]"><option value="billing" selected>Billing</option></select>
      <select name="checkout[fields][0][type]"><option value="tel" selected>Phone</option></select>
      <input type="hidden" name="checkout[fields][0][required]" value="0"><input type="checkbox" name="checkout[fields][0][required]" value="1" checked>
    </section>
  </form></body></html>`;
  const checkoutDom = new JSDOM(checkoutMarkup, { runScripts: "outside-only", url: "https://example.com/wp-admin/admin.php" });
  const checkoutWindow = checkoutDom.window;
  checkoutWindow.requestAnimationFrame = (callback) => callback();
  checkoutWindow.eval(readAsset("commerce-preview.js"));
  checkoutWindow.document.dispatchEvent(new checkoutWindow.Event("DOMContentLoaded"));
  assert.equal(checkoutWindow.document.querySelectorAll(".mobishop-commerce-card").length, 0, "Checkout preview must not render Suggested Products.");
  assert.match(checkoutWindow.document.getElementById("mobishop-commerce-preview").textContent, /Phone \*/, "Checkout preview must keep the selected fields.");
  assert.ok(checkoutWindow.document.querySelector(".mobishop-commerce-screen.is-checkout-classic"), "Checkout preview must render the selected real design.");
  const compact = checkoutWindow.document.querySelector('[name="checkout_design"][value="compact"]');
  compact.checked = true;
  compact.dispatchEvent(new checkoutWindow.Event("change", { bubbles: true }));
  assert.ok(checkoutWindow.document.querySelector(".mobishop-commerce-screen.is-checkout-compact"), "Changing checkout design must update the live preview without saving.");
  assert.match(readAsset("page-builder.css"), /\.mobishop-commerce-screen\{[^}]*overflow-y:auto[^}]*touch-action:pan-y/, "Checkout preview content must keep native mouse and touch scrolling.");
  console.log("Commerce previews: checkout designs, selected fields, no suggestions, and scrolling passed.");
}

function runUniformChromeSettingsContractTest() {
	const template = fs.readFileSync(path.join(__dirname, "../admin/pages/fixed-chrome-card.php"), "utf8");
	const styles = readAsset("chrome-layout.css");
	const chrome = readAsset("chrome-layout.js");
	const home = readAsset("home-builder.js");
	const page = readAsset("page-builder.js");
	const category = readAsset("category-builder.js");
	assert.doesNotMatch(template, /\$chrome_items\s*=\s*'product'\s*===\s*\$chrome_page_name/, "Footer functions must not change between builder pages.");
	for (const item of ["home", "categories", "search", "cart", "wishlist", "account", "orders", "share", "like", "add_to_cart"]) {
		assert.match(template, new RegExp("'" + item + "'\\s*=>"), `Every footer must expose the ${item} function.`);
	}
	assert.doesNotMatch(template, /Footer height, icon size and label size come from/, "Every footer must own its complete settings instead of borrowing another page's values.");
	assert.doesNotMatch(styles, /data-chrome-part="footer"[^}]+data-setting="height"/, "Footer height must remain visible on every page.");
	assert.match(styles, /mobishop-chrome-item-setting--logo[^}]+grid-template-columns:repeat\(3,minmax\(0,1fr\)\)/, "Logo settings must use a compact three-column grid.");
	assert.match(styles, /\.mobishop-fixed-chrome-card\[data-chrome-part="header"\]\s*\{[^}]*direction:\s*rtl;[^}]*text-align:\s*right;/, "The shared Header card must always use the same right-to-left settings flow.");
	assert.match(styles, /\.mobishop-fixed-chrome-card\[data-chrome-part="header"\] \.mobishop-page-fields\s*\{[^}]*grid-auto-flow:\s*row;/, "Header fields must keep a stable row-first order.");
	assert.match(styles, /\.mobishop-fixed-chrome-card\[data-chrome-part="header"\] \.mobishop-page-field\s*\{[^}]*align-items:\s*flex-start;[^}]*direction:\s*rtl;/, "Every Header field must start from the right like the Home element grids.");
	assert.doesNotMatch(styles, /\.mobishop-fixed-chrome-card\[data-chrome-part="footer"\][^{]*\{[^}]*direction:\s*rtl/, "The already-correct Footer field order must remain untouched.");
	assert.doesNotMatch(styles, /\.mobishop-fixed-chrome-toggle(?:\s|\.|\{|>)/, "The fixed card On/Off control must rely exclusively on the shared card component.");
	assert.doesNotMatch(template, /mobishop-fixed-chrome-toggle/, "Header and Footer markup must use the exact shared card On/Off class list.");
	assert.match(chrome, /closest\("\.mobishop-fixed-chrome-expand"\)[\s\S]*card\.classList\.toggle\("is-open",\s*opening\)/, "The shared component must own Header/Footer expand behavior on every page.");
	assert.doesNotMatch(home, /closest\("\.mobishop-fixed-chrome-expand"\)/, "Home must not keep a separate Header/Footer expand implementation.");
	assert.doesNotMatch(category, /\.mobishop-fixed-chrome-expand, \.mobishop-category-element-expand/, "Category must not keep a separate Header/Footer expand implementation.");
	assert.match(page, /button && !button\.closest\("\.mobishop-fixed-chrome-card"\)/, "Page builders must defer fixed-card expansion to the shared component.");
	assert.match(styles, /data-setting="logo_url"[^}]+grid-column:1;[^}]+grid-row:1;[\s\S]*data-setting="logo_source"[^}]+grid-column:2;[^}]+grid-row:1;[\s\S]*data-setting="subtitle"[^}]+grid-column:3;[^}]+grid-row:1;/, "Logo source must be the second visible field in the compact logo grid.");
	assert.match(template, /logo_url'\s*=>\s*0,\s*'subtitle'\s*=>\s*2,\s*'logo_text'\s*=>\s*3/, "The stored logo fields must leave the second slot for the Logo source action.");
	assert.doesNotMatch(template, /'image' === \$field\['type'\][\s\S]{0,900}mobishop-page-media-clear/, "The Logo image field must contain only its own image chooser.");
	assert.match(template, /data-setting="logo_source"[\s\S]*Logo source[\s\S]*mobishop-page-media-clear[\s\S]*Use logo text/, "Use logo text must have its own separately labelled Logo source field.");
	assert.match(styles, /data-setting="logo_source"[^}]+grid-column:2;[^}]+grid-row:1;/, "The separate Logo source field must be the second field in Logo Settings.");
	assert.match(styles, /data-setting="logo_url"[^}]+\.mobishop-page-media-url\s*\{\s*display:none;/, "The internal Logo URL must not consume a visible settings column.");
	assert.match(styles, /mobishop-chrome-item-setting--logo \.mobishop-page-field input,[\s\S]*?width:min\(100%,var\(--mobishop-settings-control-width\)\);[\s\S]*?max-width:var\(--mobishop-settings-control-width\)/, "Logo value controls must use the shared standard field width.");
	assert.match(styles, /data-setting="search_placeholder"[^}]*\.mobishop-page-text-control,[\s\S]*?width:min\(100%,var\(--mobishop-settings-control-width\)\)/, "Search placeholder must use the shared standard field width.");
	assert.match(chrome, /supported\s*=\s*\[\s*"home",\s*"categories",\s*"sale",\s*"search",\s*"cart",\s*"wishlist",\s*"account",\s*"orders",\s*"share",\s*"like",\s*"add_to_cart",?\s*\]/, "The live preview must support the same footer functions on every page, including Discounts.");
	console.log("Header/Footer settings and functions are uniform across all six page builders.");
}

function runHeaderPositionAndProductApplyAllContractTest() {
	const store = fs.readFileSync(path.join(pluginRoot, "includes", "class-mobishop-page-layout-store.php"), "utf8");
	const chrome = readAsset("chrome-layout.js");
	const flutter = fs.readFileSync(path.join(pluginRoot, "..", "lib", "features", "page_builder", "presentation", "widgets", "cms_page_chrome.dart"), "utf8");
	const sections = readAsset("settings-sections.js");
	const adminTheme = readAsset("admin-theme.css");
	const shellCss = readAsset("cms-shell.css");
	const shellScript = readAsset("cms-shell.js");
	const homeTemplate = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "home-builder.php"), "utf8");
	const pageTemplate = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "page-builder.php"), "utf8");
	const categoryTemplate = fs.readFileSync(path.join(pluginRoot, "admin", "pages", "category-builder.php"), "utf8");
	const homePreviewBridge = readAsset("flutter-home-preview-bridge.js");
	const admin = fs.readFileSync(path.join(pluginRoot, "admin", "class-mobishop-admin.php"), "utf8");
	for (const item of ["logo", "title", "search_icon", "search_bar", "back", "cart", "wishlist", "account", "orders", "support", "menu"]) {
		assert.match(store, new RegExp("self::field\\( '" + item + "_offset_x'.*'Horizontal position'.*-80, 80"), `${item} must expose horizontal positioning.`);
		assert.match(store, new RegExp("self::field\\( '" + item + "_offset_y'.*'Vertical position'.*-80, 80"), `${item} must expose vertical positioning.`);
	}
	assert.match(chrome, /positionStyle\(card,\s*item\)[\s\S]*transform:translate[\s\S]*_offset_x[\s\S]*_offset_y/, "The exact HTML preview must apply both header offsets.");
	assert.doesNotMatch(store, /self::field\( 'header_position', __\( 'Header position'/, "The redundant single-row Header position field must stay removed.");
	assert.match(store, /self::field\( 'row_1_height', __\( 'First row height'[\s\S]*self::field\( 'row_1_position', __\( 'First row position'[\s\S]*self::field\( 'row_2_height', __\( 'Second row height'[\s\S]*self::field\( 'row_2_position', __\( 'Second row position'[\s\S]*self::field\( 'row_merge', __\( 'Merge rows'/, "Multi-row Header height, position, and merge controls must remain available.");
	assert.match(chrome, /function syncHeaderRowFields[\s\S]*single\s*=\s*\[\s*"height",?\s*\][\s\S]*multiple\s*=\s*\[\s*"row_1_height",\s*"row_1_position",\s*"row_2_height",\s*"row_2_position",\s*"row_merge",?\s*\]/, "Header controls must switch immediately between the single-row and multi-row settings.");
	assert.match(chrome, /function visibleHeaderHeight[\s\S]*count\s*<=\s*1[\s\S]*effectiveRowGap[\s\S]*rowHeight/, "The exact preview must derive a multi-row Header height from its independent row settings.");
	assert.match(chrome, /function headerRows[\s\S]*rowPosition[\s\S]*align-items:[\s\S]*rowHeight/, "The exact Header preview must position each row independently inside its own height.");
	assert.match(chrome, /searchTop\s*=\s*interpolate\([\s\S]*itemTop\(\s*card,\s*regularLayout,\s*"search_bar",?\s*\)/, "The smooth Header transition must retain the selected row position.");
	assert.match(flutter, /_positionedItem[\s\S]*Transform\.translate[\s\S]*_offset_x[\s\S]*_offset_y/, "The Flutter app and preview must apply both header offsets.");
	assert.match(store, /VERSION = 25[\s\S]*saved\['version'\][\s\S]*cart_offset_y[\s\S]*orders_offset_y[\s\S]*current_offset - 2/, "Existing Cart and Orders icons must migrate upward by two pixels exactly once.");
	assert.match(flutter, /_regularHeaderHeight[\s\S]*row_1_height[\s\S]*row_2_height[\s\S]*row_merge/, "Flutter must calculate the same automatic multi-row Header height.");
	assert.match(flutter, /_positionedHeaderRow[\s\S]*header_position[\s\S]*row_1_position[\s\S]*row_2_position[\s\S]*Alignment\.topCenter[\s\S]*Alignment\.bottomCenter/, "Flutter must position every Header row independently.");
	assert.match(flutter, /fadingRegular = _rowsWithoutItems\([\s\S]*preserveEmptyRows: true/, "The scroll transition must keep the logo in its original Header row.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-preview\s*\{[\s\S]*top:\s*var\(--mobishop-preview-sticky-top,\s*134px\)/, "Home preview must use the measured CMS header height while the WordPress page scrolls.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-preview\s*\{[^}]*top:var\(--mobishop-preview-sticky-top,134px\)/, "Every page preview must share the measured CMS header offset.");
	assert.match(readAsset("category-builder.css"), /\.mobishop-category-mobile-preview\s*\{[^}]*top:\s*var\(--mobishop-preview-sticky-top,\s*134px\)/, "Category preview must share the measured CMS header offset.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-preview\s*\{[\s\S]*transform:\s*translateX\(max\(0px,\s*calc\(11\.5cqw - 41\.4px\)\)\)/, "Home phone must be centered across the complete whitespace before its 77% cards.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-preview\s*\{[^}]*transform:translateX\(max\(0px,calc\(11\.5cqw - 41\.4px\)\)\)/, "Every shared Page phone must use the same balanced centering.");
	assert.match(readAsset("category-builder.css"), /\.mobishop-category-mobile-preview\s*\{[^}]*transform:translateX\(max\(0px,calc\(11\.5cqw - 41\.4px\)\)\)/, "Category phone must use the same balanced centering.");
	assert.match(adminTheme, /\.mobishop-shared-builder-toolbar\s*\{[\s\S]*position:\s*sticky;[\s\S]*top:\s*var\(--mobishop-preview-sticky-top,\s*134px\)/, "The page action header must stay fixed directly below the CMS navigation header.");
	assert.doesNotMatch(readAsset("home-builder.css"), /\.mobishop-preview\s*\{\s*position:\s*relative;\s*top:\s*0/, "Responsive Home styles must not release the phone preview from its fixed screen position.");
	assert.doesNotMatch(readAsset("page-builder.css"), /\.mobishop-page-preview\s*\{\s*position:\s*static/, "Responsive page styles must not release the phone preview from its fixed screen position.");
	assert.doesNotMatch(readAsset("category-builder.css"), /\.mobishop-category-mobile-preview\s*\{\s*position:\s*relative;\s*top:\s*0/, "Responsive Category styles must not release the phone preview from its fixed screen position.");
	for (const template of [homeTemplate, pageTemplate, categoryTemplate]) {
		assert.match(template, /class="mobishop-builder-cards-scroll" data-mobishop-builder-cards-scroll/, "Every Builder must isolate its settings cards in the shared scroll rail.");
		assert.doesNotMatch(template, /<p[^>]*>[\s\S]{0,160}(?:Live preview —|Live mobile preview)/, "No explanatory caption may consume space below a phone preview.");
	}
	assert.match(admin, /admin_body_class[\s\S]*mobishop-cms-builder-screen[\s\S]*PAGE_BUILDER_SLUGS/, "Every Builder page must receive the fixed-workspace body class before it renders.");
	assert.match(shellCss, /body\.mobishop-cms-builder-screen #wpcontent\{[^}]*overflow:hidden!important;/, "The WordPress content viewport must not scroll behind a Builder.");
	assert.match(shellCss, /body\.mobishop-cms-builder-screen #wpbody\{[^}]*overflow-y:scroll!important;[^}]*scrollbar-gutter:stable;/, "Every Builder must reserve the same plugin scrollbar rail as the other CMS pages.");
	assert.match(shellCss, /body\.mobishop-cms-builder-screen #wpbody-content\{[^}]*display:flex;[^}]*overflow:visible!important;/, "The fixed Builder frame must leave the shared sidebar's outer gutter visible.");
	assert.match(shellCss, /body\.mobishop-cms-builder-screen #wpbody-content\{[\s\S]*height:calc\(100% - 24px\)!important;[\s\S]*margin-bottom:6px;/, "The Builder frame must extend downward without changing the phone position.");
	assert.match(readAsset("home-builder.css"), /\.mobishop-preview__device\s*\{[\s\S]*box-shadow:\s*none;/, "The Home phone frame must not cast a shadow.");
	assert.match(readAsset("page-builder.css"), /\.mobishop-page-phone\s*\{[^}]*box-shadow:none;/, "Shared page phone frames must not cast a shadow.");
	assert.match(readAsset("category-builder.css"), /\.mobishop-category-phone\s*\{[^}]*box-shadow:none;/, "The Category phone frame must not cast a shadow.");
	assert.match(shellCss, /body\.mobishop-cms-builder-screen \.mobishop-cms-shell\{[\s\S]*position:relative;[\s\S]*top:auto;/, "The CMS navigation must keep its initial position instead of moving to a sticky threshold.");
	assert.match(adminTheme, /body\.mobishop-cms-builder-screen \.mobishop-builder-cards-scroll\s*\{[\s\S]*overflow-y:\s*auto;[\s\S]*overscroll-behavior:\s*contain;/, "Only the settings-card rail may scroll inside the fixed Builder workspace.");
	assert.match(adminTheme, /body\.mobishop-cms-builder-screen :is\(\.mobishop-preview,\.mobishop-page-preview,\.mobishop-category-mobile-preview\)\s*\{[\s\S]*position:\s*relative !important;[\s\S]*overflow:\s*hidden;/, "All phone previews must keep the same viewport coordinates while cards scroll.");
	assert.match(adminTheme, /body\.mobishop-cms-builder-screen[\s\S]*\.mobishop-shared-builder-toolbar\s*\{[\s\S]*position:\s*relative;[\s\S]*top:\s*auto;/, "The page toolbar must live outside the card rail and never be crossed by cards.");
	assert.doesNotMatch(shellScript, /resetDocumentScroll|window\.scrollTo/, "Every CMS view, including Builders, must preserve the WordPress document scrollbar.");
	assert.match(shellScript, /syncBuilderScreen\(payload\.builderScreen\)/, "Dynamic CMS navigation must preserve the fixed Builder workspace after view changes.");
	assert.match(homePreviewBridge, /data-mobishop-builder-cards-scroll[\s\S]*\(cards \|\| window\)\.scrollBy/, "Keyboard navigation must scroll the card rail rather than the whole page.");
	assert.match(flutter, /'search_bar',[\s\S]*_searchBar\(context, _resolvedAction\(context, 'search'\), color\)/, "The morphing search bar must retain its saved position.");
	assert.match(sections, /dataset\.applyProductSettings = scope[\s\S]*Apply to all/, "Quick Add and Wishlist panels must render independent Apply to all buttons.");
	assert.match(sections, /closest\("\[data-apply-product-settings\]"\)[\s\S]*applyProductSettings\(button\)/, "The Apply to all buttons must invoke the copy operation.");
	assert.match(sections, /document\.querySelectorAll\("input\[name\]:not\(\[type=hidden\]\),select\[name\],textarea\[name\]"\)[\s\S]*setSettingValue/, "Apply to all must update every visible matching card control immediately.");
	assert.match(admin, /wp_ajax_mobishop_apply_product_icon_settings[\s\S]*MobiShop_Layout_Store[\s\S]*MobiShop_Page_Layout_Store/, "The server operation must persist product settings across Home and all page layouts.");
	assert.match(admin, /'quick_add'[\s\S]*'wishlist'[\s\S]*\$keys = 'quick_add' === \$scope/, "Quick Add and Wishlist copy profiles must remain independent.");
	console.log("Header positioning and global product icon copy contracts are complete.");
}

if (require.main === module) {
  runHomeBuilderTest();
  runMergeControlsContractTest();
  runCategoryBuilderTest();
  runPageBuilderTest();
  runWishlistElementPickerTest();
  runChromeComposerTest();
  runDynamicChromeComposerBootTest();
  runCollapsedHeaderToggleTest();
	runFooterPreviewControlsTest();
	runProductFooterButtonPreviewTest();
	runChromeCopyPasteAndLogoMediaTest();
	runUnsavedChangesDialogTest();
	runCommercePreviewTest();
	runUniformChromeSettingsContractTest();
	runHeaderPositionAndProductApplyAllContractTest();
  console.log("Builder browser contract tests: ok");
}

module.exports = { homeMarkup, categoryRow };

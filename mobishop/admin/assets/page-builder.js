(function ($) {
	"use strict";
	var root = document.querySelector(".mobishop-page-builder");
	if (!root) { return; }
	var list = document.getElementById("mobishop-page-elements");
	var preview = document.getElementById("mobishop-page-live-preview");
	var form = root.querySelector("form");
	var phoneScreen = root.querySelector(".mobishop-page-phone__screen");
	var dragged = null;
	var frame = 0;
	var activePreviewElement = "";
	var config = window.mobishopPageBuilder || {};
	var products = Array.isArray(config.products) ? config.products : [];
	var previewCollapseProgress = 0;
	var wishlistPicker = document.getElementById("mobishop-wishlist-element-picker");
	var recommendationClipboard = null;

	function array(value) { return Array.prototype.slice.call(value || []); }
	function escapeHtml(value) { return String(value || "").replace(/[&<>"']/g, function (c) { return {"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#039;"}[c]; }); }
	function field(scope, suffix) { var items = scope ? scope.querySelectorAll('[name$="[' + suffix + ']"]') : []; return items.length ? items[items.length - 1] : null; }
	function value(scope, suffix, fallback) { var item = field(scope, suffix); return item ? item.value : fallback; }
	function checked(scope, suffix, fallback) { var item = field(scope, suffix); return item ? item.checked : fallback; }
	function color(scope, suffix, fallback) { var result = value(scope, suffix, fallback); return /^#[0-9a-f]{6}$/i.test(result) ? result : fallback; }
	function number(scope, suffix, fallback) { var result = Number(value(scope, suffix, fallback)); return isFinite(result) ? result : fallback; }
	function icon(name) { return '<span class="mobishop-app-icon mobishop-app-icon--' + name + '" aria-hidden="true"></span>'; }
	function money(item) { return escapeHtml(item && item.price ? item.price : "450 ج.م"); }
	function sampleProducts() { return products.length ? products : [{name:"طقم أطفال كيديا",price:"450 ج.م",image_url:""},{name:"كوليكشن جديد",price:"390 ج.م",image_url:""},{name:"ملابس أطفال",price:"320 ج.م",image_url:""},{name:"عرض خاص",price:"275 ج.م",image_url:""}]; }
	function actionPosition(value) { var top=String(value).indexOf("top_")===0,start=String(value).slice(-6)==="_start";return "top:"+(top?"5px":"auto")+";bottom:"+(top?"auto":"5px")+";inset-inline-start:"+(start?"5px":"auto")+";inset-inline-end:"+(start?"auto":"5px")+";right:auto;left:auto;"; }
	function quickAdd(card) { var variant=value(card,"quick_add_icon_variant","bag"),style=value(card,"quick_add_icon_style","outline"),name=variant==="cart"?"cart":variant==="basket"?"basket":"bag",size=Math.max(10,Math.min(36,number(card,"quick_add_icon_size",22))),shell=Math.max(10,Math.min(64,number(card,"quick_add_background_size",40))),background=checked(card,"quick_add_show_background",true)?color(card,"quick_add_background_color","#FFFFFF"):"transparent";return '<span class="mobishop-app-quick-add is-'+escapeHtml(style)+'" style="'+actionPosition(value(card,"quick_add_position","bottom_end"))+'width:'+shell+'px;height:'+shell+'px;border-radius:'+number(card,"quick_add_radius",24)+'px;background:'+background+';color:'+color(card,"quick_add_icon_color","#1F2933")+';--quick-add-icon-size:'+size+'px">'+icon(name)+(variant==="bag"?'<b>+</b>':'')+'</span>'; }
	function productWishlist(card) { var variant=value(card,"product_wishlist_icon_variant","heart"),size=Math.max(10,Math.min(36,number(card,"product_wishlist_icon_size",20))),shell=Math.max(20,Math.min(64,number(card,"product_wishlist_background_size",40))),background=checked(card,"product_wishlist_show_background",true)?color(card,"product_wishlist_background_color","#FFFFFF"):"transparent";return '<span class="mobishop-app-product-wishlist is-'+escapeHtml(value(card,"product_wishlist_icon_style","outline"))+'" style="'+actionPosition(value(card,"product_wishlist_position","top_end"))+'width:'+shell+'px;height:'+shell+'px;border-radius:'+number(card,"product_wishlist_radius",24)+'px;background:'+background+';color:'+color(card,"product_wishlist_icon_color","#1F2933")+';--wishlist-icon-size:'+size+'px">'+icon(variant==="bookmark"?"bookmark":"heart")+'</span>'; }
	function markDirty() { form.dispatchEvent(new window.CustomEvent("mobishop:dirty", { bubbles: true })); }
	function productTabs(card) {
		var raw = value(card, "tabs_json", "");
		try {
			var parsed = JSON.parse(raw);
			if (Array.isArray(parsed)) {
				return parsed.filter(function (tab) { return tab && tab.enabled !== false && tab.label; }).slice(0, 10);
			}
		} catch (error) {}
		return [{label:"Overview",target:"overview",enabled:true},{label:"Reviews",target:"reviews",enabled:true},{label:"Recommend",target:"recommend",enabled:true}];
	}
	function syncProductTabs(editor) {
		if (!editor) { return; }
		var rows = array(editor.querySelectorAll(".mobishop-product-tab-row")).map(function (row) {
			return {
				label: (row.querySelector(".mobishop-product-tab-label").value || "").trim(),
				target: row.querySelector(".mobishop-product-tab-target").value || "overview",
				enabled: row.querySelector(".mobishop-product-tab-enabled input").checked
			};
		}).filter(function (tab) { return tab.label; }).slice(0, 10);
		var input = editor.querySelector(".mobishop-product-tabs-json");
		input.value = JSON.stringify(rows);
		input.dispatchEvent(new window.Event("input", { bubbles: true }));
	}
	function productTabRow(editor) {
		var row = document.createElement("div");
		row.className = "mobishop-product-tab-row";
		row.innerHTML = '<input type="text" class="mobishop-product-tab-label" value="New tab" placeholder="Tab label"><select class="mobishop-product-tab-target"><option value="overview">Overview / product information</option><option value="variations">Variations</option><option value="description">Description</option><option value="reviews">Reviews</option><option value="recommend">Related products</option></select><label class="mobishop-product-tab-enabled"><input type="checkbox" checked>Show</label><button type="button" class="button mobishop-product-tab-remove" aria-label="Remove tab"><span class="dashicons dashicons-trash"></span></button>';
		editor.querySelector(".mobishop-product-tabs-rows").appendChild(row);
		syncProductTabs(editor);
	}
	function wishlistPreviewState() {
		var selected = form.querySelector('[name="layout[settings][wishlist_preview_state]"]:checked');
		return selected && ["sign_in", "empty", "products"].indexOf(selected.value) !== -1 ? selected.value : "products";
	}
	function wishlistAccessMode() {
		var selected = form.querySelector('[name="layout[settings][wishlist_access_mode]"]:checked');
		return selected && selected.value === "guest" ? "guest" : "sign_in_required";
	}
	function applyWishlistAccessMode() {
		if (root.dataset.page !== "wishlist") { return; }
		var guest = wishlistAccessMode() === "guest";
		var signInOption = form.querySelector('[data-wishlist-preview-state="sign_in"]');
		var signInRadio = signInOption && signInOption.querySelector('input[type="radio"]');
		if (signInOption) {
			signInOption.classList.toggle("is-disabled", guest);
			signInOption.setAttribute("aria-disabled", guest ? "true" : "false");
		}
		if (signInRadio) { signInRadio.disabled = guest; }
		if (guest && wishlistPreviewState() === "sign_in") {
			var empty = form.querySelector('[name="layout[settings][wishlist_preview_state]"][value="empty"]');
			if (empty) { empty.checked = true; }
		}
	}
	function applyWishlistPreviewState(options) {
		if (root.dataset.page !== "wishlist") { return; }
		var state = wishlistPreviewState();
		array(list.querySelectorAll("[data-wishlist-state]")).forEach(function (card) {
			var active = card.dataset.wishlistState === state;
			card.hidden = !active;
			card.classList.toggle("is-wishlist-state-hidden", !active);
			if (active && options && options.open) {
				var body = card.querySelector(":scope > .mobishop-page-card__body");
				card.classList.add("is-open");
				if (body) { body.hidden = false; }
				var expand = card.querySelector(".mobishop-page-expand");
				if (expand) { expand.setAttribute("aria-expanded", "true"); }
				focusPreview(card);
			}
		});
		if (wishlistPicker) {
			array(wishlistPicker.querySelectorAll("[data-wishlist-add-type]")).forEach(function (choice) {
				var visible = choice.dataset.wishlistState === state;
				choice.hidden = !visible;
				choice.disabled = !visible;
			});
		}
	}

	function openWishlistPicker() {
		if (!wishlistPicker) { return; }
		applyWishlistPreviewState();
		wishlistPicker.hidden = false;
		wishlistPicker.setAttribute("aria-hidden", "false");
		document.body.classList.add("mobishop-wishlist-picker-open");
		var firstChoice = wishlistPicker.querySelector("[data-wishlist-add-type]:not([hidden])");
		if (firstChoice) { firstChoice.focus(); }
	}

	function closeWishlistPicker() {
		if (!wishlistPicker) { return; }
		wishlistPicker.hidden = true;
		wishlistPicker.setAttribute("aria-hidden", "true");
		document.body.classList.remove("mobishop-wishlist-picker-open");
	}

	function updateIndexes() {
		array(list.querySelectorAll(".mobishop-page-card")).forEach(function (card, index) {
			array(card.querySelectorAll("[name]")).forEach(function (input) {
				if (/^layout\[elements\]\[[^\]]+\]/.test(input.name)) { input.name = input.name.replace(/layout\[elements\]\[[^\]]+\]/, "layout[elements][" + index + "]"); }
			});
		});
	}

	function duplicateWishlistElement(card) {
		var clone = card.cloneNode(true);
		var controls = array(card.querySelectorAll("input,select,textarea"));
		array(clone.querySelectorAll("input,select,textarea")).forEach(function (target, index) {
			var source = controls[index];
			if (!source) { return; }
			if (target.type === "checkbox" || target.type === "radio") { target.checked = source.checked; }
			else { target.value = source.value; }
		});
		var type = card.dataset.element || "element";
		var instance = type + "__" + Date.now().toString(36) + "_" + Math.random().toString(36).slice(2, 7);
		clone.dataset.instanceId = instance;
		var idInput = clone.querySelector(".mobishop-page-element-id");
		if (idInput) { idInput.value = instance; }
		var remove = clone.querySelector(".mobishop-page-remove");
		if (remove) { remove.hidden = false; }
		clone.classList.add("is-open");
		var body = clone.querySelector(":scope > .mobishop-page-card__body");
		if (body) { body.hidden = false; }
		card.insertAdjacentElement("afterend", clone);
		updateIndexes();
		markDirty();
		schedulePreview();
		focusPreview(clone);
	}
	function addWishlistElement(type) {
		var source = type && list.querySelector('[data-element="' + type + '"]');
		if (!source || source.dataset.wishlistState !== wishlistPreviewState()) { return; }
		duplicateWishlistElement(source);
		closeWishlistPicker();
	}

	function productCards(card, forcedLimit) {
		var columns = Math.max(1, Math.min(4, Math.round(number(card, "columns", 2))));
		var configuredLimit = forcedLimit || number(card, "products_per_page", number(card, "limit", 4));
		var limit = configuredLimit === "all" ? 6 : Math.min(Math.max(1, configuredLimit), 6);
		var items = sampleProducts().slice(0, limit);
		var style = value(card, "card_style", "outlined");
		var gap = number(card, "gap", 12);
		var outline = style === "outlined" ? "border:" + Math.max(0, Math.min(6, number(card, "card_outline_width", 1))) + "px solid " + color(card, "card_outline_color", "#2F806E") + ";" : "";
		return '<div class="mobishop-app-products" style="--columns:' + columns + ';gap:' + gap + 'px">' + items.map(function (item) {
			var image = item.image_url ? '<img src="' + escapeHtml(item.image_url) + '" alt="">' : '<span class="mobishop-app-product__fallback">K</span>';
			var showQuickAdd = card.dataset.element === "related_products"
				? checked(card, "show_quick_add", true) && checked(card, "quick_add_enabled", true)
				: field(card, "show_quick_add") ? checked(card, "show_quick_add", true) : checked(card, "quick_add_enabled", true);
			var copy = (checked(card, "show_name", true) ? '<strong>' + escapeHtml(item.name || "MobiShop product") + '</strong>' : "") + (checked(card, "show_rating", false) ? '<small class="mobishop-app-rating">★ 4.8</small>' : "") + (checked(card, "show_price", true) ? '<b>' + money(item) + '</b>' : "") + (checked(card, "show_regular_price", false) ? '<del>520 ج.م</del>' : "");
			return '<article class="mobishop-app-product is-' + style + '" style="' + outline + 'border-radius:' + number(card, "card_radius", 0) + 'px"><div class="mobishop-app-product__image" style="aspect-ratio:' + number(card, "image_ratio", 1) + '">' + image + (checked(card, "show_wishlist", false) ? productWishlist(card) : "") + (showQuickAdd ? quickAdd(card) : "") + (checked(card, "show_badge", false) ? '<b class="mobishop-app-badge">SALE</b>' : "") + '</div>' + (copy ? '<div class="mobishop-app-product__copy">' + copy + '</div>' : "") + '</article>';
		}).join("") + '</div>';
	}

	function wishlistMessage(card, signIn) {
		var imageUrl = value(card, "illustration_url", "");
		var illustration = imageUrl
			? '<img class="mobishop-app-wishlist-illustration" src="' + escapeHtml(imageUrl) + '" alt="">'
			: '<span class="mobishop-app-wishlist-bag" aria-hidden="true"><i></i></span>';
		var buttonStyle = value(card, "button_style", "outline");
		return '<section class="mobishop-app-empty mobishop-app-wishlist-message" style="padding-top:' + number(card, "top_spacing", 56) + 'px;padding-bottom:' + number(card, "bottom_spacing", 96) + 'px;--wishlist-illustration-size:' + number(card, "illustration_size", 104) + 'px;--wishlist-content-gap:' + number(card, "content_gap", 16) + 'px">' +
			illustration +
			'<h3 style="font-size:' + number(card, "title_size", 18) + 'px;font-weight:' + escapeHtml(value(card, "title_weight", "700")) + '">' + escapeHtml(value(card, "title", signIn ? "Sign in to view your wishlist" : "Your wishlist is empty")) + '</h3>' +
			(checked(card, "show_description", !signIn) ? '<p style="font-size:' + number(card, "description_size", 14) + 'px">' + escapeHtml(value(card, "description", "")) + '</p>' : "") +
			(checked(card, "show_button", true) ? '<button class="is-' + escapeHtml(buttonStyle) + '" style="width:' + number(card, "button_width", 220) + 'px;height:' + number(card, "button_height", 52) + 'px;border-radius:' + number(card, "button_radius", 26) + 'px;border:' + number(card, "button_border_width", 1.5) + 'px solid ' + color(card, "button_border_color", "#1D1D1D") + ';background:' + (buttonStyle === "filled" ? color(card, "button_color", "#1D1D1D") : "transparent") + ';color:' + color(card, "button_text_color", "#1D1D1D") + '">' + escapeHtml(value(card, "button_label", signIn ? "Sign In" : "Go Shopping")) + '</button>' : "") +
			'</section>';
	}

	function renderHeader(card) {
		var titles = { catalog: "المنتجات", product: "", wishlist: "المفضلة", account: "حسابي" };
		if (window.MobiShopChromePreview) { return window.MobiShopChromePreview.renderHeader(card, titles[root.dataset.page] || "المنتجات", { collapseProgress: previewCollapseProgress, page: root.dataset.page }); }
		if (!card || !checked(card, "enabled", true)) { return ""; }
		var showBar = value(card, "search_style", "icon") === "bar" && checked(card, "show_search", true);
		var title = escapeHtml(value(card, "title", root.dataset.page === "account" ? "حسابي" : root.dataset.page === "product" ? "" : "المنتجات"));
		var actions = "";
		if (checked(card, "show_search", true) && !showBar) { actions += icon("search"); }
		if (checked(card, "show_wishlist", false)) { actions += icon("heart"); }
		if (checked(card, "show_cart", true)) { actions += icon("bag"); }
		if (checked(card, "show_account", false)) { actions += icon("person"); }
		return '<header class="mobishop-app-header" style="height:' + number(card, "height", 64) + 'px;background:' + color(card, "background_color", "#FFFFFF") + ';color:' + color(card, "title_color", "#1F2933") + '"><span class="mobishop-app-header__leading">' + (checked(card, "show_back", true) ? icon("back") : "") + '</span><div class="mobishop-app-header__title">' + (showBar ? '<div class="mobishop-app-search" style="height:' + number(card, "search_height", 40) + 'px;border-radius:' + number(card, "search_radius", 14) + 'px;background:' + color(card, "search_background", "#F1F3F4") + ';color:' + color(card, "search_text_color", "#5F6368") + '">' + icon("search") + '<span>' + escapeHtml(value(card, "search_placeholder", "Search products")) + '</span>' + (checked(card, "show_voice_search", false) ? icon("mic") : "") + '</div>' : '<strong>' + title + '</strong>') + '</div><div class="mobishop-app-header__actions">' + actions + '</div></header>';
	}

	function pagination(card) {
		var mode = value(card, "pagination_mode", "load_more");
		if (mode === "none" || mode === "automatic") { return ""; }
		return '<div class="mobishop-app-pagination" style="margin-top:' + number(card, "pagination_spacing", 16) + 'px">' + (mode === "numbers" ? '<button>1</button><button>2</button><button>3</button>' : '<button style="height:' + number(card, "pagination_size", 44) + 'px;background:' + color(card, "pagination_color", "#1F6F61") + ';color:' + color(card, "pagination_text_color", "#FFFFFF") + ';border-radius:' + number(card, "pagination_radius", 14) + 'px">' + escapeHtml(value(card, "pagination_label", "Load more")) + '</button>') + '</div>';
	}

	function previewQuantity() {
		return '<section class="mobishop-app-purchase-inline"><strong>الكمية</strong><div class="mobishop-app-quantity"><button>−</button><b>1</b><button>＋</button></div></section>';
	}

	function previewElement(card) {
		var id = card.dataset.element || "element";
		var first = sampleProducts()[0] || {};
		if (id === "product_grid" || id === "wishlist_grid") {
			return '<section class="mobishop-app-section">' + productCards(card, 4) + (id === "product_grid" ? pagination(card) : "") + '</section>';
		}
		if (id === "product_tabs") {
			var tabs = productTabs(card);
			return '<nav class="mobishop-app-section mobishop-app-product-tabs" style="display:flex;overflow-x:auto;height:' + number(card, "height", 64) + 'px;align-items:stretch;background:#fff;color:' + color(card, "inactive_color", "#6B6B6B") + '">' + tabs.map(function (tab, index) { return '<b style="flex:1 0 110px;display:grid;place-items:center;color:' + (index === 0 ? color(card, "active_color", "#1D1D1D") : "inherit") + ';border-bottom:' + (index === 0 ? "3px solid currentColor" : "0") + ';padding:8px">' + escapeHtml(tab.label) + '</b>'; }).join("") + '</nav>';
		}
		if (id === "related_products" || /_recommendations$/.test(id)) { return '<section class="mobishop-app-section mobishop-app-wishlist-recommendations" style="padding-inline:' + number(card, "section_padding", 16) + 'px"><h2 style="font-size:' + number(card, "title_size", 20) + 'px;font-weight:' + escapeHtml(value(card, "title_weight", "700")) + ';margin-bottom:' + number(card, "title_bottom_spacing", 18) + 'px">' + escapeHtml(value(card, "title", "You may also like")) + '</h2>' + productCards(card, value(card, "limit", "4").toLowerCase() === "all" ? "all" : number(card, "limit", 4)) + '</section>'; }
		if (id === "size_chart_content") {
			var sizes=["XS","S","M","L","XL"],style=value(card,"layout_style","list"),rowColor=color(card,"row_color","#F6F8F7"),accent=color(card,"accent_color","#2F806E");
			return '<section class="mobishop-app-section mobishop-app-size-chart is-'+escapeHtml(style)+'" style="color:'+color(card,"text_color","#1F2933")+'"><h2 style="font-size:'+number(card,"title_size",24)+'px">'+escapeHtml(value(card,"title","Size chart"))+'</h2>'+(checked(card,"show_description",true)?'<p>'+escapeHtml(value(card,"description","Choose the size that fits you best."))+'</p>':'')+'<div class="mobishop-app-size-chart__rows">'+sizes.map(function(size,index){return '<div style="min-height:'+number(card,"row_height",52)+'px;background:'+rowColor+';border-color:'+(index===2?accent:"transparent")+'">'+size+'</div>';}).join("")+'</div></section>';
		}
		if (id === "filter_bar") {
			var buttons = [];
			if (checked(card, "show_filter", true)) { buttons.push(icon("filter") + '<b>فلتر</b>'); }
			if (checked(card, "filter_price", true)) { buttons.push(icon("price") + '<b>السعر</b>'); }
			if (checked(card, "filter_sale", true)) { buttons.push(icon("sale") + '<b>العروض</b>'); }
			if (checked(card, "filter_brand", true)) { buttons.push(icon("brand") + '<b>العلامة</b>'); }
			if (checked(card, "filter_size", true)) { buttons.push(icon("size") + '<b>المقاس</b>'); }
			if (checked(card, "show_sort", true)) { buttons.push(icon("sort") + '<b>ترتيب</b>'); }
			return '<div class="mobishop-app-filter' + (checked(card, "sticky", false) ? " is-sticky" : "") + '" style="width:' + number(card, "block_width", 100) + '%;height:' + number(card, "block_height", 56) + 'px;gap:' + number(card, "button_gap", 8) + 'px;background:' + color(card, "background_color", "#FFFFFF") + ';--icon-size:' + number(card, "icon_size", 22) + 'px;--icon-color:' + color(card, "icon_color", "#1F2933") + ';--icon-offset-y:' + number(card, "filter_icon_offset_y", -2) + 'px">' + buttons.map(function (button) { return '<button style="border-color:' + color(card, "border_color", "#DDE3E8") + ';border-radius:' + number(card, "button_radius", 12) + 'px">' + button + '</button>'; }).join("") + (checked(card, "show_result_count", false) ? '<small>24 منتج</small>' : "") + '</div>';
		}
		if (id === "image_gallery") {
			var image = first.image_url ? '<img src="' + escapeHtml(first.image_url) + '" alt="">' : '<span class="mobishop-app-gallery__fallback">MOBISHOP</span>';
			return '<section class="mobishop-app-gallery" style="aspect-ratio:' + number(card, "aspect_ratio", .75) + ';--gallery-fit:' + escapeHtml(value(card, "fit", "contain")) + ';background:' + color(card, "background_color", "#F4F2F3") + '">' + image + (checked(card, "show_counter", true) ? '<span class="mobishop-app-gallery__count" style="background:' + color(card, "counter_background", "#8A8585") + ';color:' + color(card, "counter_text_color", "#FFFFFF") + '">1 / 4</span>' : "") + (checked(card, "show_thumbnails", false) ? '<span class="mobishop-app-gallery__thumbnails">● ● ●</span>' : "") + (checked(card, "enable_zoom", false) ? icon("zoom") : "") + '</section>';
		}
		if (id === "product_summary") {
			return '<section class="mobishop-app-summary">' + (checked(card, "show_badge", false) ? '<span class="mobishop-app-sale">خصم</span>' : "") + '<div style="display:flex;justify-content:space-between;align-items:center">' + (checked(card, "show_price", true) ? '<div class="mobishop-app-price"><b>' + money(first) + '</b>' + (checked(card, "show_regular_price", true) ? '<del>520 ج.م</del>' : "") + '</div>' : "") + (checked(card, "show_rating", true) ? '<div class="mobishop-app-stars">★★★★★ ' + (checked(card, "show_review_count", true) ? '<u>252</u>' : '') + '</div>' : "") + '</div>' + (checked(card, "show_name", true) ? '<h2>' + escapeHtml(first.name || "Toddler Girl Dress") + '</h2>' : "") + (checked(card, "show_sku", false) ? '<small>SKU: MOBISHOP-001</small>' : "") + (checked(card, "show_ean", false) ? '<small>EAN: <span dir="ltr">0400638133390</span></small>' : "") + (checked(card, "show_stock", false) ? '<small class="mobishop-app-stock">متوفر</small>' : "") + '</section>';
		}
		if (id === "variations") {
			return '<section class="mobishop-app-variations"><h3>اللون <span>وردي</span></h3><div><button class="is-selected">وردي</button><button>أصفر</button></div><h3>المقاس</h3><div><button>2Y</button><button class="is-selected">3Y</button><button>4Y</button></div></section>' + (checked(card, "show_quantity", false) ? previewQuantity() : "");
		}
		if (id === "purchase_bar") {
			var variationsCard = list.querySelector('[data-element="variations"]');
			var quantityBelowOptions = variationsCard && checked(variationsCard, "enabled", true) && checked(variationsCard, "show_quantity", false);
			return !quantityBelowOptions && checked(card, "show_quantity", false) ? previewQuantity() : "";
		}
		if (id === "description") {
			return '<section class="mobishop-app-details"><h3>الوصف والتفاصيل</h3>' + (checked(card, "show_description", true) ? '<p>خامات مريحة وجودة مناسبة للأطفال.</p>' : "") + (checked(card, "show_attributes", true) ? '<div><span>الخامة</span><b>قطن</b></div><div><span>اللون</span><b>وردي</b></div>' : "") + (checked(card, "show_shipping", true) ? '<div><span>الشحن</span><b>2–5 أيام</b></div>' : "") + '</section>';
		}
		if (id === "reviews") { return '<section class="mobishop-app-reviews"><h3>' + escapeHtml(value(card, "title", "Reviews")) + ' (252) ›</h3><b>4.5</b><span>★★★★☆</span><small>Small 1% · True to size 99% · Large 0%</small></section>'; }
		if (id === "sign_in_state") { return wishlistMessage(card, true); }
		if (id === "empty_state") { return wishlistMessage(card, false); }
		if (id === "account_summary") { return '<section class="mobishop-app-account-summary is-' + value(card, "card_style", "elevated") + '"><span class="mobishop-app-avatar" style="width:' + number(card, "avatar_size", 66) + 'px;height:' + number(card, "avatar_size", 66) + 'px">B</span><div><strong>' + escapeHtml(value(card, "guest_title", "بسمة زيدان")) + '</strong>' + (checked(card, "show_email", true) ? '<small>customer@example.com</small>' : "") + (checked(card, "show_addresses", true) ? '<small>العناوين</small>' : "") + (checked(card, "show_profile", true) ? '<small>الملف الشخصي</small>' : "") + '</div></section>'; }
		if (id === "account_menu") {
			var menu = [["orders","طلباتي"],["addresses","العناوين المحفوظة"],["profile","بيانات حسابي"],["support","خدمة العملاء"]].filter(function (item) { return checked(card, "show_" + item[0], true); });
			return '<section class="mobishop-app-account-menu is-' + value(card, "style", "list") + '" style="--menu-color:' + color(card, "icon_color", "#1F6F61") + '">' + menu.map(function (item) { return '<div>' + icon(item[0]) + '<b>' + item[1] + '</b>' + icon("chevron") + '</div>'; }).join("") + '</section>';
		}
		if (id === "logout_button") { return '<button class="mobishop-app-logout is-' + value(card, "style", "outline") + '" style="--logout-color:' + color(card, "color", "#B42318") + '">' + icon("logout") + escapeHtml(value(card, "label", "تسجيل الخروج")) + '</button>'; }
		return "";
	}

	function renderFooter(card) {
		if (window.MobiShopChromePreview) { return window.MobiShopChromePreview.renderFooter(card, { page: root.dataset.page }); }
		if (!card || !checked(card, "enabled", true)) { return ""; }
		if (value(card, "style", "navigation") === "product_action") {
			return '<footer class="mobishop-app-footer mobishop-app-footer--product" style="height:' + number(card, "height", 84) + 'px;background:' + color(card, "background_color", "#FFFFFF") + '">' + (checked(card, "show_share", true) ? '<span>' + icon("share") + '<b>' + escapeHtml(value(card, "share_label", "مشاركة")) + '</b></span>' : "") + (checked(card, "show_like", true) ? '<span>' + icon("heart") + '<b>' + escapeHtml(value(card, "like_label", "إعجاب")) + '</b></span>' : "") + (checked(card, "show_add_to_cart", true) ? '<button style="background:' + color(card, "button_color", "#1F2933") + ';color:' + color(card, "button_text_color", "#FFFFFF") + ';border-radius:' + number(card, "button_radius", 28) + 'px">' + escapeHtml(value(card, "add_to_cart_label", "أضف للحقيبة")) + '</button>' : "") + '</footer>';
		}
		var nav = [];
		if (checked(card, "show_home", true)) { nav.push(["home","الرئيسية"]); }
		if (checked(card, "show_categories", true)) { nav.push(["categories","الأقسام"]); }
		if (checked(card, "show_wishlist", true)) { nav.push(["heart","المفضلة"]); }
		if (checked(card, "show_account", true)) { nav.push(["person","حسابي"]); }
		return '<footer class="mobishop-app-footer" style="height:' + number(card, "height", 72) + 'px;background:' + color(card, "background_color", "#FFFFFF") + ';color:' + color(card, "inactive_color", "#6B7280") + '">' + nav.map(function (item, index) { return '<span' + (index === 0 ? ' class="is-active" style="color:' + color(card, "active_color", "#1F6F61") + '"' : "") + '>' + icon(item[0]) + (checked(card, "show_labels", true) ? '<b>' + item[1] + '</b>' : "") + '</span>'; }).join("") + '</footer>';
	}

	function renderPreview() {
		frame = 0;
		var header = root.querySelector('[data-element="header"]');
		var footer = root.querySelector('[data-element="footer"]');
		var pageBackgroundInput = form.querySelector('[name="layout[settings][page_background_color]"]');
		var pageBackground = root.dataset.page === "product" && pageBackgroundInput && /^#[0-9a-f]{6}$/i.test(pageBackgroundInput.value) ? pageBackgroundInput.value : root.dataset.page === "product" ? "#FFFFFF" : "";
		var html = renderHeader(header) + '<main class="mobishop-app-page mobishop-app-page--' + escapeHtml(root.dataset.page || "page") + '"' + (pageBackground ? ' style="background:' + escapeHtml(pageBackground) + '"' : '') + '>';
		array(list.querySelectorAll(".mobishop-page-card")).forEach(function (card) { if (!card.hidden && checked(card, "enabled", true)) { var background=value(card,"background_color","").trim()||"transparent",mergeUp=number(card,"margin_top",0),mergeDown=number(card,"margin_bottom",0),legacySpace=number(card,"padding_vertical",0);html += '<div class="mobishop-page-element-frame" style="margin:0;transform:translateY('+(mergeDown-mergeUp)+'px);padding:'+number(card,"space_up",legacySpace)+'px '+number(card,"padding_horizontal",0)+'px '+number(card,"space_down",legacySpace)+'px;background:'+escapeHtml(background)+'">'+previewElement(card)+'</div>'; } });
		html += '</main>' + renderFooter(footer);
		preview.innerHTML = html;
		var headerNode = preview.querySelector(".mobishop-app-header");
		var footerNode = preview.querySelector(".mobishop-app-footer");
		if (headerNode) { headerNode.classList.add("mobishop-page-preview-header"); }
		if (footerNode) { footerNode.classList.add("mobishop-page-preview-footer"); }
		array(preview.querySelectorAll(".mobishop-app-product")).forEach(function (node) { node.classList.add("mobishop-page-preview-product"); });
		array(list.querySelectorAll(".mobishop-page-card:not([hidden])")).forEach(function (card, index) {
			var rendered = preview.querySelectorAll(".mobishop-app-page > *")[index];
			if (rendered) { rendered.classList.add("mobishop-page-preview-element"); rendered.dataset.previewElement = card.dataset.instanceId || card.dataset.element || ""; }
		});
		if(activePreviewElement){var active=activePreviewElement==="header"?preview.querySelector(".mobishop-page-preview-header"):activePreviewElement==="footer"?preview.querySelector(".mobishop-page-preview-footer"):preview.querySelector('[data-preview-element="'+activePreviewElement+'"]');if(active){active.classList.add("is-editor-focused");}}
	}
	function focusPreview(card) {
		if (!card || !preview) { return; }
		var part = card.dataset.instanceId || card.dataset.element || "";
		activePreviewElement=part;
		var target = part === "header" ? preview.querySelector(".mobishop-page-preview-header") : part === "footer" ? preview.querySelector(".mobishop-page-preview-footer") : preview.querySelector('[data-preview-element="' + part + '"]');
		array(preview.querySelectorAll(".is-editor-focused")).forEach(function (node) { node.classList.remove("is-editor-focused"); });
		if (target) { target.classList.add("is-editor-focused"); target.scrollIntoView({behavior:"smooth",block:"center"}); }
	}
	function schedulePreview() {
		var requestFrame = window.requestAnimationFrame || function (callback) { callback(); return 0; };
		var cancelFrame = window.cancelAnimationFrame || function () {};
		if (frame) { cancelFrame(frame); }
		frame = requestFrame(renderPreview);
	}

	root.addEventListener("click", function (event) {
		var collapseAll = event.target.closest("#mobishop-collapse-all");
		var expandAll = event.target.closest("#mobishop-expand-all");
		if (root.dataset.page === "wishlist" && event.target.closest("#mobishop-add-element")) {
			openWishlistPicker();
			return;
		}
		if (event.target.closest("[data-mobishop-close-wishlist-picker]")) {
			closeWishlistPicker();
			return;
		}
		var wishlistChoice = event.target.closest("[data-wishlist-add-type]");
		if (wishlistChoice) {
			addWishlistElement(wishlistChoice.dataset.wishlistAddType);
			return;
		}
		if (collapseAll || expandAll) {
			var opening = Boolean(expandAll);
			array(root.querySelectorAll(".mobishop-page-card:not(.mobishop-fixed-chrome-card)")).forEach(function (card) {
				var body = card.querySelector(":scope > .mobishop-page-card__body");
				var toggle = card.querySelector(":scope > .mobishop-page-card__header .mobishop-page-expand, :scope > .mobishop-page-card__header .mobishop-fixed-chrome-expand");
				if (body) { body.hidden = !opening; }
				card.classList.toggle("is-open", opening);
				if (toggle) { toggle.setAttribute("aria-expanded", opening ? "true" : "false"); }
			});
			return;
		}
		var duplicate = event.target.closest(".mobishop-page-duplicate");
		if (duplicate) {
			duplicateWishlistElement(duplicate.closest(".mobishop-page-card"));
			return;
		}
		var copyRecommendation = event.target.closest(".mobishop-recommendation-copy");
		if (copyRecommendation) {
			var copyCard = copyRecommendation.closest(".mobishop-page-card");
			recommendationClipboard = {};
			array(copyCard.querySelectorAll(".mobishop-page-card__body [name]")).forEach(function (control) {
				var match = control.name.match(/\[settings\]\[([^\]]+)\]$/);
				if (match) { recommendationClipboard[match[1]] = control.type === "checkbox" ? control.checked : control.value; }
			});
			copyRecommendation.classList.add("is-copied");
			window.setTimeout(function () { copyRecommendation.classList.remove("is-copied"); }, 900);
			return;
		}
		var pasteRecommendation = event.target.closest(".mobishop-recommendation-paste");
		if (pasteRecommendation && recommendationClipboard) {
			var pasteCard = pasteRecommendation.closest(".mobishop-page-card");
			array(pasteCard.querySelectorAll(".mobishop-page-card__body [name]")).forEach(function (control) {
				var match = control.name.match(/\[settings\]\[([^\]]+)\]$/);
				if (!match || !Object.prototype.hasOwnProperty.call(recommendationClipboard, match[1])) { return; }
				if (control.type === "checkbox") { control.checked = Boolean(recommendationClipboard[match[1]]); }
				else { control.value = recommendationClipboard[match[1]]; }
				control.dispatchEvent(new window.Event("input", { bubbles: true }));
				control.dispatchEvent(new window.Event("change", { bubbles: true }));
			});
			markDirty();
			schedulePreview();
			return;
		}
		var addTab = event.target.closest(".mobishop-product-tab-add");
		if (addTab) {
			var editor = addTab.closest(".mobishop-product-tabs-editor");
			if (editor.querySelectorAll(".mobishop-product-tab-row").length < 10) {
				productTabRow(editor);
				markDirty();
			}
			return;
		}
		var removeTab = event.target.closest(".mobishop-product-tab-remove");
		if (removeTab) {
			var tabEditor = removeTab.closest(".mobishop-product-tabs-editor");
			if (tabEditor.querySelectorAll(".mobishop-product-tab-row").length > 1) {
				removeTab.closest(".mobishop-product-tab-row").remove();
				syncProductTabs(tabEditor);
				markDirty();
			}
			return;
		}
		var remove = event.target.closest(".mobishop-page-remove");
		if (remove) {
			var removableCard = remove.closest(".mobishop-page-card");
			if (removableCard && removableCard.dataset.instanceId !== removableCard.dataset.element) {
				removableCard.remove();
				updateIndexes();
				markDirty();
				schedulePreview();
			}
			return;
		}
		var button = event.target.closest(".mobishop-page-expand");
		var media = event.target.closest(".mobishop-page-media-choose, .mobishop-page-media-preview");
		if (button && !button.closest(".mobishop-fixed-chrome-card")) { var card = button.closest(".mobishop-page-card"); var body = card.querySelector(".mobishop-page-card__body"); card.classList.toggle("is-open"); body.hidden = !card.classList.contains("is-open"); return; }
		if (media && !media.closest(".mobishop-fixed-chrome-card") && window.wp && wp.media) { var mediaField = media.closest(".mobishop-page-field--image"); var mediaFrame = wp.media({title:"Choose image",button:{text:"Use image"},multiple:false}); mediaFrame.on("select", function () { var attachment = mediaFrame.state().get("selection").first().toJSON(); var input = mediaField.querySelector(".mobishop-page-media-url"); var image = mediaField.querySelector(".mobishop-page-media-preview"); input.value = attachment.url || ""; image.src = attachment.url || ""; image.hidden = !attachment.url; markDirty(); schedulePreview(); }); mediaFrame.open(); }
	});

	document.addEventListener("keydown", function (event) {
		if (event.key === "Escape" && wishlistPicker && !wishlistPicker.hidden) {
			closeWishlistPicker();
		}
	});
	root.addEventListener("change", schedulePreview);
	root.addEventListener("input", schedulePreview);
	root.addEventListener("input", function (event) {
		var editor = event.target.closest && event.target.closest(".mobishop-product-tabs-editor");
		if (editor && !event.target.classList.contains("mobishop-product-tabs-json")) { syncProductTabs(editor); }
	});
	root.addEventListener("change", function (event) {
		var editor = event.target.closest && event.target.closest(".mobishop-product-tabs-editor");
		if (editor && !event.target.classList.contains("mobishop-product-tabs-json")) { syncProductTabs(editor); }
	});
	root.addEventListener("click", function (event) {
		var option = event.target.closest(".mobishop-wishlist-access-option, .mobishop-wishlist-preview-option");
		var radio = option && option.querySelector('input[type="radio"]');
		if (!radio || event.target === radio || radio.checked) { return; }
		event.preventDefault();
		radio.checked = true;
		radio.dispatchEvent(new window.Event("input", { bubbles: true }));
		radio.dispatchEvent(new window.Event("change", { bubbles: true }));
	});
	root.addEventListener("change", function (event) {
		if (event.target.matches('[name="layout[settings][wishlist_preview_state]"]')) {
			applyWishlistPreviewState();
			markDirty();
			document.dispatchEvent(new window.CustomEvent("mobishop:page-layout-changed", {
				detail: { page: "wishlist", wishlistPreviewState: event.target.value },
			}));
			return;
		}
		if (!event.target.matches('[name="layout[settings][wishlist_access_mode]"]')) { return; }
		applyWishlistAccessMode();
		applyWishlistPreviewState();
		markDirty();
		document.dispatchEvent(new window.CustomEvent("mobishop:page-layout-changed", {
			detail: { page: "wishlist", wishlistAccessMode: event.target.value },
		}));
	});
	// Clicking an empty builder area must release a previously focused control.
	// Otherwise ArrowUp/ArrowDown keep changing that control and the page appears
	// stuck instead of scrolling in the requested direction.
	root.addEventListener("pointerdown", function (event) {
		var target = event.target;
		var active = window.document.activeElement;
		var interactive = target && target.closest && target.closest("input, select, textarea, button, a, label, [contenteditable='true'], .mobishop-page-drag, .mobishop-builder-drag");
		if (!interactive && active && root.contains(active) && /^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test(active.tagName) && typeof active.blur === "function") {
			active.blur();
		}
	});
	root.addEventListener("click", function (event) {
		var card=event.target.closest(".mobishop-page-card");
		if(card && event.target.closest(".mobishop-page-card__header")){focusPreview(card);}
	});
	list.addEventListener("pointerdown", function (event) { var handle = event.target.closest(".mobishop-page-drag"); var card = handle ? handle.closest(".mobishop-page-card") : null; if (card) { card.draggable = true; } });
	list.addEventListener("dragstart", function (event) { var card = event.target.closest(".mobishop-page-card"); if (!card || !card.draggable) { event.preventDefault(); return; } dragged = card; card.classList.add("is-dragging"); });
	list.addEventListener("dragover", function (event) { if (!dragged) { return; } event.preventDefault(); var target = event.target.closest(".mobishop-page-card"); if (!target || target === dragged) { return; } var rect = target.getBoundingClientRect(); target.insertAdjacentElement(event.clientY > rect.top + rect.height / 2 ? "afterend" : "beforebegin", dragged); });
	list.addEventListener("dragend", function () { if (dragged) { dragged.classList.remove("is-dragging"); dragged.draggable = false; } dragged = null; updateIndexes(); markDirty(); schedulePreview(); });
	form.addEventListener("submit", function () { updateIndexes(); var button = root.querySelector('button[type="submit"],input[type="submit"]'); if (button) { button.disabled = true; button.setAttribute("aria-busy", "true"); } });
	window.addEventListener("pageshow", function () { var button = root.querySelector('button[type="submit"],input[type="submit"]'); if (button) { button.disabled = false; button.removeAttribute("aria-busy"); } });
	if (phoneScreen) { phoneScreen.addEventListener("scroll", function () { previewCollapseProgress=Math.max(0,Math.min(1,phoneScreen.scrollTop/64));if(window.MobiShopChromePreview){window.MobiShopChromePreview.updateHeaderProgress(preview.querySelector(".mobishop-app-header"),previewCollapseProgress);} }, {passive:true}); }
	if ($ && $.fn && $.fn.sortable) { $(list).sortable({handle:".mobishop-page-drag",items:"> .mobishop-page-card",update:function(){updateIndexes();markDirty();schedulePreview();}}); }
	updateIndexes(); applyWishlistAccessMode(); applyWishlistPreviewState(); renderPreview();
}(window.jQuery));

/* Candidate: non-Home wishlist recommendation actions only. Existing PHP vocabulary retained. */
(function () {
  'use strict';
  var root = document.querySelector('.mobishop-page-builder');
  if (!root) return;
  var config = window.mobishopPageBuilder || {};
  var choices = config.actionChoices || (window.mobishopHomeBuilder || {}).actionChoices || {};
  function refresh(type, changed) {
    var name = String(type.name || '').replace(/\[action_type\]$/, '[action_value]');
    var current = Array.from(root.querySelectorAll('[name$="[action_value]"]')).find(function (f) { return f.name === name; });
    if (!current) return;
    var box = current.closest('.mobishop-page-field');
    if (!box) return;
    var kind = String(type.value || ''), value = changed ? '' : String(current.value || '');
    if (!['product', 'category', 'url', 'none'].includes(kind)) return;
    var field;
    if (kind === 'category') {
      field = document.createElement('select');
      field.add(new Option('Choose category', ''));
      (Array.isArray(choices[kind]) ? choices[kind] : []).forEach(function (choice) {
        field.add(new Option(String(choice.label || choice.value), String(choice.value)));
      });
      if (value && !Array.from(field.options).some(function (o) { return o.value === value; })) {
        field.add(new Option('Current destination: ' + value, value));
      }
    } else {
      field = document.createElement('input');
      field.type = kind === 'url' ? 'url' : 'hidden';
      if (kind === 'url') field.placeholder = 'App page link';
    }
    field.name = current.name;
    field.className = current.className;
    field.value = kind === 'none' ? '' : value;
    box.hidden = kind === 'none' || kind === 'product';
    // Keep none's empty hidden value serializable; do not normalize it to Home's empty type.
    field.disabled = false;
    current.replaceWith(field);
    validateUrl(type, field);
    if (kind === 'url') { var hint = box.querySelector('.mobishop-action-url-hint'); if (!hint) { hint = document.createElement('small'); hint.className = 'mobishop-action-url-hint'; box.appendChild(hint); } hint.textContent = 'Use an app page link from this store.'; }
    var hint = box.querySelector('.mobishop-action-url-hint'); if (hint) hint.hidden = kind !== 'url';
  }
  function validateUrl(type, field) {
    if (type.value !== 'url') { field.setCustomValidity(''); return true; }
    var store = (window.mobishopPageBuilder || {}).storeUrl;
    var valid = false;
    try {
      var base = new URL(store), link = new URL(field.value), route = link.searchParams.get('mobishop_page');
      if (base.hostname && link.protocol === 'https:' && !link.username && !link.password && link.hostname === base.hostname && link.port === base.port && link.pathname.replace(/\/+$/, '') === base.pathname.replace(/\/+$/, '') && route && route.length <= 1700 && !route.includes('\\')) {
        var parsed = new URL(route, 'https://app-route.invalid');
        valid = route[0] === '/' && route[1] !== '/' && !parsed.hash && /^\/(?:products|categories(?:\/[1-9][0-9]*)?|product\/[1-9][0-9]*|brand\/[1-9][0-9]*|brands|collection\/[a-zA-Z0-9_%\-]+|search|wishlist|cart|checkout|account)?$/.test(parsed.pathname) && Array.from(parsed.searchParams.keys()).every(function(k) { return ['q','name','collection','brand','view'].includes(k); });
      }
    } catch (_) {}
    field.setCustomValidity(valid ? '' : store ? 'Enter an app page link from this store.' : 'Store connection is still loading. Try again.');
    return valid;
  }
  function all(scope) { (scope || root).querySelectorAll('[name$="[action_type]"]').forEach(function (type) { refresh(type, false); }); }
  document.addEventListener('mobishop:action-choices', function (event) { choices = event.detail || {}; all(); });
  // Programmatic hydration changes must preserve the loaded value. Trusted user type changes clear cross-type IDs.
  root.addEventListener('change', function (event) {
    if (String(event.target.name || '').endsWith('[action_type]')) refresh(event.target, event.isTrusted);
  });
  root.addEventListener('input', function(event) { if (!String(event.target.name || '').endsWith('[action_value]')) return; var name=event.target.name.replace(/\[action_value\]$/, '[action_type]'); var type=Array.from(root.querySelectorAll('[name$="[action_type]"]')).find(function(f){return f.name===name;}); if(type)validateUrl(type,event.target); });
  var form=root.querySelector('form'); if(form)form.addEventListener('submit', function(event){var valid=true;root.querySelectorAll('[name$="[action_type]"]').forEach(function(type){var name=type.name.replace(/\[action_type\]$/, '[action_value]');var field=Array.from(root.querySelectorAll('[name$="[action_value]"]')).find(function(f){return f.name===name;});if(field&&!validateUrl(type,field))valid=false;});if(!valid){event.preventDefault();event.stopImmediatePropagation();form.reportValidity();}},true);
  new MutationObserver(function (records) {
    records.forEach(function (record) { record.addedNodes.forEach(function (node) {
      if (node.nodeType === 1 && node.matches('.mobishop-page-card')) all(node);
    }); });
  }).observe(root, { childList: true, subtree: true });
  all();
})();

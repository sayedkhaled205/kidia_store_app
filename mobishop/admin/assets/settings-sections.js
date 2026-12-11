(function () {
	"use strict";

	var labels = {
		image: "Image Settings",
		text: "Text & Content",
		content_data: "Content & Data",
		carousel_actions: "Actions & Navigation",
		card_layout: "Card Layout",
		carousel_visibility: "Visibility & Display",
		wishlist_products: "Wishlist Products",
		related_products: "Related Products",
		quick_add: "Quick Add",
		carousel_wishlist: "Wishlist",
		layout: "Layout & Spacing",
		colors: "Colors & Appearance",
		actions: "Actions & Navigation",
		visibility: "Visibility & Display",
		products: "Products & Data",
		search: "Search Settings",
		cart: "Cart Settings",
		wishlist: "Wishlist Settings",
		account: "Account Settings",
		icons: "Icons",
		pagination: "Pagination",
		section_layout: "Section Layout Settings",
		filter_options: "Available Filters",
		general: "General Settings"
	};
	var sectionLayoutPattern = /\[(?:margin_top|margin_bottom|space_up|space_down|block_background|element_background_color)\]$/;

	function sectionFor(node) {
		if (node.classList.contains("mobishop-section-layout-field")) { return "section_layout"; }
		if (node.classList.contains("mobishop-promo-action-setting")) { return "actions"; }
		if (node.classList.contains("mobishop-slider-image-setting")) { return "image"; }
		if (node.classList.contains("mobishop-category-grid-image-setting")) { return "image"; }
		var value = ((node.querySelector("label") || {}).textContent || "") + " " +
			Array.prototype.map.call(node.querySelectorAll("input,select,textarea"), function (input) { return input.name || ""; }).join(" ");
		value = value.toLowerCase();
		if (Array.prototype.some.call(node.querySelectorAll("input,select,textarea"), function (input) { return sectionLayoutPattern.test(input.name || ""); })) { return "section_layout"; }
		if (/quick_add|quick add/.test(value)) { return "cart"; }
		if (/product_wishlist|product wishlist/.test(value)) { return "wishlist"; }
		if (/pagination|products_per_page|load more|loader/.test(value)) { return "pagination"; }
		if (/search/.test(value)) { return "search"; }
		if (/cart|bag/.test(value)) { return "cart"; }
		if (/account|profile|avatar/.test(value)) { return "account"; }
		if (/icon/.test(value)) { return "icons"; }
		if (/image|logo|photo|thumbnail|gallery|video|media|fit|zoom/.test(value)) { return "image"; }
		if (/action|url|link|route|product_id|category_id|brand|collection/.test(value)) { return "actions"; }
		if (/source|manual_product|limit|columns|product|sort|filter/.test(value)) { return "products"; }
		if (/show|hide|enabled|visible|visibility|sticky/.test(value)) { return "visibility"; }
		if (/color|background|border|shadow|effect|style|radius|shape/.test(value)) { return "colors"; }
		if (/title|subtitle|label|text|font|description|placeholder|line_height/.test(value)) { return "text"; }
		if (/height|width|size|gap|padding|spacing|margin|ratio|layout|align|position|order/.test(value)) { return "layout"; }
		return "general";
	}

	function addHeadings(container) {
		if (!container) { return; }
		var homeBlock = container.closest("[data-type]");
		var pageElement = container.closest("[data-element]");
		var productType = homeBlock && /^(product_carousel|product_grid)$/.test(homeBlock.dataset.type) ? homeBlock.dataset.type : "";
		if (!productType && pageElement && /^(product_grid|wishlist_grid)$/.test(pageElement.dataset.element)) { productType = pageElement.dataset.element; }
		if (productType) {
			if (container.dataset.mobishopSectioned !== "1") {
				Array.prototype.forEach.call(container.querySelectorAll(":scope > .mobishop-builder-grid"), function (grid) {
					Array.prototype.slice.call(grid.children).forEach(function (field) { container.insertBefore(field, grid); });
					grid.remove();
				});
			}
			// Captured Catalog fields may already be sectioned before this script runs.
			container.querySelectorAll('input[name$="[settings][price_prefix]"]').forEach(function (input) {
				var field = input.closest('.mobishop-page-field,.mobishop-builder-field');
				if (!field || field.parentElement !== container) return;
				var heading = field.previousElementSibling;
				while (heading && !heading.classList.contains('mobishop-settings-section-title')) { heading = heading.previousElementSibling; }
				input.type = 'hidden';
				container.appendChild(input);
				field.remove();
				if (heading) {
					var sibling = heading.nextElementSibling;
					while (sibling && sibling.matches('input[type="hidden"]')) { sibling = sibling.nextElementSibling; }
					if (!sibling || sibling.classList.contains('mobishop-settings-section-title')) { heading.remove(); }
				}
			});
		}
		if (container.dataset.mobishopSectioned === "1") { compactHomeProductGrid(container); groupArrowControls(container); groupViewAllControls(container); return; }
		Array.prototype.forEach.call(container.querySelectorAll(":scope > .mobishop-settings-section-title"), function (heading) { heading.remove(); });
		var children = Array.prototype.filter.call(container.children, function (node) {
			return !node.classList.contains("mobishop-settings-section-title") && (node.querySelector("input,select,textarea,button") || node.matches("label"));
		});
		var buckets = {};
		children.forEach(function (node) {
			var section = sectionFor(node);
			var element = pageElement;
			/* Category keeps its opening, column, and visibility controls together with Layout & Spacing. */
			if (container.classList.contains("mobishop-category-general-fields") && /^(visibility|products|general)$/.test(section)) {
				section = "layout";
			}
			if (productType && section !== "section_layout") {
				var productInput = node.querySelector("input[name],select[name],textarea[name]");
				var productMatch = productInput && productInput.name.match(/\[settings\]\[([^\]]+)\]/);
				var productKey = productMatch ? productMatch[1] : "";
				if (/^(title|subtitle|source|limit|category_id|product_ids)$/.test(productKey) || (homeBlock && homeBlock.dataset.type === "product_grid" && productKey === "brand_id")) { section = "content_data"; }
				else if (/^(show_view_all|view_all_(label|position|alignment|style|shape)|action_type|action_value|show_arrows|arrow_style|arrow_position|arrow_placement|arrow_gap|arrow_size|arrow_color|arrow_background)$/.test(productKey)) { section = "carousel_actions"; }
				else if (/^(card_style|item_width|columns|gap|image_ratio|card_radius|enable_image_swipe)$/.test(productKey)) { section = "card_layout"; }
				else if (/^(show_name|show_price|show_regular_price|show_badge|show_rating)$/.test(productKey)) { section = "carousel_visibility"; }
				else if (/^quick_add_/.test(productKey)) { section = "quick_add"; }
				else if (/^(show_wishlist|product_wishlist_)/.test(productKey)) { section = "carousel_wishlist"; }
				else if (/^pagination_|^products_per_page$/.test(productKey)) { section = "pagination"; }
			}
			if (homeBlock && homeBlock.dataset.type === "product_grid") {
				if (/^(title|subtitle)(?:_(?:ar|en))?$/.test(productKey)) { section = "text"; }
				else if (/^(image_radius|image_inset|image_padding|price_color|price_area_background_color|content_horizontal_padding|content_top_padding|content_bottom_padding)$/.test(productKey)) { section = "card_layout"; }
			}
			if (element && element.dataset.element === "wishlist_grid" && /^(image|layout|colors|products|card_layout|content_data|carousel_visibility)$/.test(section)) {
				section = "wishlist_products";
			}
			if (element && (element.dataset.element === "related_products" || /_recommendations$/.test(element.dataset.element)) && section !== "section_layout") {
				section = "related_products";
			}
			if (element && element.dataset.element === "filter_bar" && section !== "section_layout") {
				var input = node.querySelector("input[name],select[name],textarea[name]");
				var match = input && input.name.match(/\[settings\]\[([^\]]+)\]/);
				var key = match ? match[1] : "";
				if (/^(sticky|show_filter|show_sort|show_result_count)$/.test(key)) { section = "visibility"; }
				else if (/^filter_(price|sale|brand|size)$/.test(key)) { section = "filter_options"; }
				else if (/color$/.test(key)) { section = "colors"; }
				else { section = "layout"; }
			}
			if (element && /^(empty_state|sign_in_state)$/.test(element.dataset.element) && section !== "section_layout") {
				var emptyInput = node.querySelector("input[name],select[name],textarea[name]");
				var emptyMatch = emptyInput && emptyInput.name.match(/\[settings\]\[([^\]]+)\]/);
				var emptyKey = emptyMatch ? emptyMatch[1] : "";
				if (/^(title|title_size|title_weight|description|description_size|show_description|button_label|button_action|show_button)$/.test(emptyKey)) { section = "text"; }
			}
			if (!buckets[section]) { buckets[section] = []; }
			buckets[section].push(node);
		});
		var sectionOrder = Object.keys(labels);
		if (homeBlock && homeBlock.dataset.type === "product_grid") { sectionOrder = ["text"].concat(sectionOrder.filter(function (key) { return key !== "text"; })); }
		if (container.classList.contains("mobishop-category-general-fields")) {
			sectionOrder = sectionOrder.filter(function (section) { return section !== "layout"; });
			sectionOrder.push("layout");
		}
		sectionOrder.forEach(function (section) {
			if (buckets[section] && buckets[section].length) {
				var heading = document.createElement("div");
				heading.className = "mobishop-settings-section-title mobishop-settings-section-title--" + section;
				heading.textContent = pageElement && pageElement.dataset.element === "wishlist_grid" && section === "quick_add"
					? "Cart Settings"
					: pageElement && pageElement.dataset.element === "wishlist_grid" && section === "carousel_wishlist"
						? "Wishlist Settings"
						: labels[section];
				container.appendChild(heading);
				buckets[section].forEach(function (node) { container.appendChild(node); });
			}
		});
		container.classList.add("mobishop-sectioned-settings-grid");
		var finalHeading = container.querySelector(":scope > .mobishop-settings-section-title--section_layout");
		if (finalHeading) {
			var sectionLayoutPanel = document.createElement("section");
			sectionLayoutPanel.className = "mobishop-section-layout-panel";
			var sectionLayoutHost = isolatedSectionLayoutHost(container);
			sectionLayoutHost.appendChild(sectionLayoutPanel);
			sectionLayoutPanel.appendChild(finalHeading);
			sectionLayoutPanel.appendChild(buildSectionLayoutGrid(buckets.section_layout || []));
			sectionLayoutHost.classList.add("has-section-layout-settings");
		}
		if (productType) {
			buildProductIconPanel(container, "quick_add", "quick_add_enabled");
			buildProductIconPanel(container, "carousel_wishlist", "show_wishlist");
		}
		container.dataset.mobishopSectioned = "1";
		compactHomeProductGrid(container);
		groupArrowControls(container);
		groupViewAllControls(container);
	}

	// One Home row; move existing named controls so save and destination listeners stay intact.
	function groupViewAllControls(container) {
		if (!container.closest('.mobishop-builder-block[data-type="product_grid"]') || !container.classList.contains('mobishop-builder-settings-content')) return;
		var toggle = container.querySelector('input[type="checkbox"][name$="[settings][show_view_all]"]');
		var toggleField = toggle && toggle.closest('.mobishop-builder-field');
		if (!toggleField) return;
		var row = container.querySelector('.mobishop-product-view-all-row');
		if (!row) { row = container.ownerDocument.createElement('div'); row.className = 'mobishop-product-view-all-row'; toggleField.before(row); }
		if (toggleField.parentElement !== row) row.prepend(toggleField);
		var controls = row.querySelector('.mobishop-product-view-all-controls');
		if (!controls) { controls = container.ownerDocument.createElement('div'); controls.className = 'mobishop-product-view-all-controls'; row.appendChild(controls); }
		['view_all_label','action_type','action_value','view_all_position','view_all_alignment','view_all_style','view_all_shape'].forEach(function (key) {
			var input = container.querySelector('[name$="[settings][' + key + ']"]'), field = input && input.closest('.mobishop-builder-field');
			if (field && field.parentElement !== controls) controls.appendChild(field);
		});
		controls.hidden = !toggle.checked;
	}

	// Move the existing controls into one row; their names, values and listeners stay intact.
	function groupArrowControls(container) {
		var block = container.closest('.mobishop-builder-block[data-type="product_grid"],.mobishop-builder-block[data-type="quick_links"]');
		if (!block || !container.classList.contains('mobishop-builder-settings-content')) return;
		var toggle = container.querySelector('input[type="checkbox"][name$="[settings][show_arrows]"]');
		var toggleField = toggle && toggle.closest('.mobishop-builder-field');
		if (!toggleField) return;
		var row = container.querySelector('.mobishop-carousel-arrow-row');
		if (!row) {
			row = container.ownerDocument.createElement('div');
			row.className = 'mobishop-carousel-arrow-row';
			toggleField.before(row);
		}
		['show_arrows','arrow_position','arrow_placement','arrow_gap','arrow_style','arrow_size','arrow_color','arrow_background'].forEach(function (key) {
			var control = key === 'show_arrows' ? toggle : container.querySelector('[name$="[settings][' + key + ']"]');
			var field = control && control.closest('.mobishop-builder-field');
			if (field && field.parentElement !== row) row.appendChild(field);
		});
	}

	// Home Product Grid editor organization only. Move existing controls, never clone values.
	function compactHomeProductGrid(container) {
		var block = container.closest('.mobishop-builder-block[data-type="product_grid"]');
		if (!block || !container.classList.contains('mobishop-builder-settings-content')) return;
		block.classList.add('mobishop-home-product-grid-compact');
		var fields = Array.prototype.filter.call(container.children, function (node) { return node.classList.contains('mobishop-builder-field'); });
		function key(field) { var input = field.querySelector('[name*="[settings]"]'); var match = input && input.name.match(/\[settings\]\[([^\]]+)\]/); return match ? match[1] : ''; }
		function heading(section) { return container.querySelector(':scope > .mobishop-settings-section-title--' + section); }
		var text = heading('text');
		var textFields = fields.filter(function (field) { return /^(title|subtitle)(?:_(?:ar|en))?$/.test(key(field)); });
		if (textFields.length) {
			if (!text) { text = document.createElement('div'); text.className = 'mobishop-settings-section-title mobishop-settings-section-title--text'; text.textContent = labels.text; }
			var first = container.firstElementChild;
			if (first !== text) container.insertBefore(text, first);
			var cursor = text;
			textFields.forEach(function (field) { if (cursor.nextElementSibling !== field) cursor.after(field); cursor = field; });
		}
		var layout = heading('card_layout');
		if (layout) {
			var cursor = layout;
			fields.filter(function (field) { return /^(image_radius|image_inset|image_padding|price_color|price_area_background_color|content_horizontal_padding|content_top_padding|content_bottom_padding)$/.test(key(field)); }).forEach(function (field) { if (cursor.nextElementSibling !== field) cursor.after(field); cursor = field; });
		}
		var visibility = heading('carousel_visibility');
		var row = container.querySelector(':scope > .mobishop-home-product-visibility-row');
		var toggles = fields.filter(function (field) { return /^(show_name|show_price|show_regular_price|show_rating|show_badge)$/.test(key(field)); });
		if (visibility && toggles.length) {
			if (!row) { row = document.createElement('div'); row.className = 'mobishop-home-product-visibility-row'; visibility.after(row); }
			toggles.forEach(function (field) { row.appendChild(field); });
		}
		['image', 'colors', 'products', 'content_data'].forEach(function (section) {
			var title = heading(section); if (!title) return;
			var next = title.nextElementSibling;
			while (next && next.matches('input[type="hidden"]')) next = next.nextElementSibling;
			if (!next || next.classList.contains('mobishop-settings-section-title') || next.classList.contains('mobishop-product-icon-panel')) title.remove();
		});
	}

	/*
	 * Mount the shared layout controls beside the settings wrapper, never inside
	 * it. This prevents a preceding settings section's grid, direction, spacing,
	 * or product-specific rules from becoming the panel's layout context.
	 */
	function isolatedSectionLayoutHost(container) {
		return container.closest(".mobishop-builder-block__body,.mobishop-page-card__body") || container;
	}

	function productSettingKey(field) {
		var input = field.querySelector("input[name],select[name],textarea[name]");
		var match = input && input.name.match(/\[settings\]\[([^\]]+)\]/);
		return match ? match[1] : "";
	}

	function buildProductIconPanel(container, section, enabledKey) {
		var heading = container.querySelector(":scope > .mobishop-settings-section-title--" + section);
		if (!heading) { return; }
		var fields = [], cursor = heading.nextElementSibling;
		while (cursor && !cursor.classList.contains("mobishop-settings-section-title") && !cursor.classList.contains("mobishop-section-layout-panel") && !cursor.classList.contains("mobishop-product-icon-panel")) {
			fields.push(cursor);
			cursor = cursor.nextElementSibling;
		}
		var panel = document.createElement("section");
		panel.className = "mobishop-product-icon-panel mobishop-product-icon-panel--" + section;
		var body = document.createElement("div");
		body.className = "mobishop-product-icon-panel__body";
		container.insertBefore(panel, heading);
		panel.appendChild(heading);
		var scope = section === "quick_add" ? "quick_add" : "wishlist";
		var apply = document.createElement("button");
		apply.type = "button";
		apply.className = "button mobishop-product-apply-all";
		apply.dataset.applyProductSettings = scope;
		apply.textContent = (window.mobishopProductApplyAll && window.mobishopProductApplyAll.labels && window.mobishopProductApplyAll.labels.apply) || "Apply to all";
		heading.appendChild(apply);
		var status = document.createElement("span");
		status.className = "mobishop-product-apply-all-status";
		status.setAttribute("role", "status");
		heading.appendChild(status);
		panel.appendChild(body);
		fields.forEach(function (field) {
			var key = productSettingKey(field);
			field.classList.add("mobishop-product-icon-field", "mobishop-product-icon-field--" + key);
			if (key === enabledKey) {
				var toggle = field.querySelector('input[type="checkbox"]');
				var label = field.querySelector('label:not(.mobishop-page-toggle)');
				if (toggle && label) toggle.setAttribute('aria-label', label.textContent.trim());
				heading.appendChild(field);
				heading.classList.add("has-product-icon-toggle");
			} else {
				body.appendChild(field);
			}
		});
	}

	function settingValue(input) {
		if (input.type === "checkbox") { return input.checked; }
		return input.value;
	}

	function setSettingValue(input, value) {
		if (input.type === "checkbox") { input.checked = !!value; }
		else { input.value = String(value); }
		input.dispatchEvent(new Event("input", { bubbles: true }));
		input.dispatchEvent(new Event("change", { bubbles: true }));
	}

	function applyProductSettings(button) {
		var panel = button.closest(".mobishop-product-icon-panel");
		var scope = button.dataset.applyProductSettings;
		var prefix = scope === "quick_add" ? /^quick_add_/ : /^(show_wishlist|product_wishlist_)/;
		var settings = {};
		Array.prototype.forEach.call(panel.querySelectorAll("input[name]:not([type=hidden]),select[name],textarea[name]"), function (input) {
			var key = productSettingKey(input.closest(".mobishop-builder-field,.mobishop-page-field") || input.parentElement);
			if (prefix.test(key)) { settings[key] = settingValue(input); }
		});
		Array.prototype.forEach.call(document.querySelectorAll("input[name]:not([type=hidden]),select[name],textarea[name]"), function (input) {
			var match = input.name.match(/\[settings\]\[([^\]]+)\]/);
			var key = match ? match[1] : "";
			if (Object.prototype.hasOwnProperty.call(settings, key)) { setSettingValue(input, settings[key]); }
		});
		var config = window.mobishopProductApplyAll || {};
		var status = panel.querySelector(".mobishop-product-apply-all-status");
		button.disabled = true;
		button.textContent = config.labels && config.labels.working || "Applying…";
		var data = new FormData();
		data.append("action", "mobishop_apply_product_icon_settings");
		data.append("nonce", config.nonce || "");
		data.append("scope", scope);
		data.append("settings", JSON.stringify(settings));
		window.fetch(config.ajaxUrl || window.ajaxurl, { method: "POST", credentials: "same-origin", body: data })
			.then(function (response) { return response.json(); })
			.then(function (result) {
				if (!result || !result.success) { throw new Error(""); }
				status.textContent = result.data && result.data.message || "Applied";
			})
			.catch(function () { status.textContent = config.labels && config.labels.error || "Could not apply these settings."; })
			.finally(function () {
				button.disabled = false;
				button.textContent = config.labels && config.labels.apply || "Apply to all";
			});
	}

	function sectionLayoutKey(field) {
		var input = field.querySelector("input[name],select[name],textarea[name]");
		var match = input && input.name.match(/\[([^\]]+)\]$/);
		return match ? match[1] : "";
	}

	function buildSectionLayoutGrid(fields) {
		var grid = document.createElement("div");
		grid.className = "mobishop-section-layout-grid";
		var groups = [
			{ name: "merge", keys: ["margin_top", "margin_bottom"] },
			{ name: "space", keys: ["space_up", "space_down"] },
			{ name: "background", keys: ["block_background", "background_color", "element_background_color"] }
		];
		var used = [];
		groups.forEach(function (group) {
			var column = document.createElement("div");
			column.className = "mobishop-section-layout-column mobishop-section-layout-column--" + group.name;
			group.keys.forEach(function (key) {
				fields.forEach(function (field) {
					if (used.indexOf(field) === -1 && sectionLayoutKey(field) === key) {
						used.push(field);
						column.appendChild(field);
					}
				});
			});
			grid.appendChild(column);
		});
		fields.forEach(function (field) {
			if (used.indexOf(field) === -1) { grid.lastElementChild.appendChild(field); }
		});
		return grid;
	}

	function sectionAll(root) {
		root = root || document;
		var selector = ".mobishop-page-fields,.mobishop-builder-settings-content,.mobishop-category-settings,.mobishop-category-general-fields";
		var containers = Array.prototype.slice.call(root.querySelectorAll(selector));
		if (root.matches && root.matches(selector)) { containers.unshift(root); }
		containers.forEach(function (container) {
			/* Header/footer settings have their own item-based organization. */
			if (!container.closest(".mobishop-chrome-settings")) { addHeadings(container); }
			organizeRelatedProductFields(container);
		});
		enhanceProductPositions(root);
		enhanceBooleanToggles(root);
		updateRanges(root);
	}

	function organizeRelatedProductFields(container) {
		if (!container.closest('.mobishop-page-card[data-element="related_products"]') ||
			container.dataset.mobishopRelatedProducts === "1") return;
		var fields = Array.prototype.filter.call(container.children, function (node) {
			return node.classList.contains("mobishop-page-field") &&
				!node.classList.contains("mobishop-section-layout-field");
		});
		if (!fields.length) return;
		container.dataset.mobishopRelatedProducts = "1";
		var document = container.ownerDocument;
		var groups = {visibility: [], text: [], card_layout: [], quick_add: [], carousel_wishlist: []};
		var quickAdd = [];
		fields.forEach(function (field) {
			var key = productSettingKey(field);
			if (key === "quick_add_enabled" || key === "show_quick_add") {
				var input = field.querySelector('input[type="checkbox"]');
				if (input) quickAdd.push({field: field, input: input});
			}
			var section = /^quick_add_|^show_quick_add$/.test(key) ? "quick_add"
				: /^(show_wishlist|product_wishlist_)/.test(key) ? "carousel_wishlist"
				: /^show_|^enable_image_swipe$/.test(key) ? "visibility"
				: key === "title" ? "text" : "card_layout";
			groups[section].push(field);
		});
		if (quickAdd.length === 2) {
			// Both saved flags are still understood by installed builds. Present their
			// effective value in one switch and update both named fields together.
			var field = document.createElement("div");
			field.className = "mobishop-page-field";
			var title = document.createElement("label");
			title.textContent = "Show quick add";
			var label = document.createElement("label");
			label.className = "mobishop-page-toggle";
			var toggle = document.createElement("input");
			toggle.type = "checkbox";
			toggle.setAttribute("aria-label", title.textContent);
			label.appendChild(toggle);
			field.append(title, label);
			var refresh = function () { toggle.checked = quickAdd.every(function (pair) { return pair.input.checked; }); };
			quickAdd.forEach(function (pair) {
				pair.field.hidden = true;
				pair.input.addEventListener("input", refresh);
				pair.input.addEventListener("change", refresh);
			});
			toggle.addEventListener("change", function () {
				var checked = toggle.checked;
				var changed = quickAdd.filter(function (pair) { return pair.input.checked !== checked; });
				quickAdd.forEach(function (pair) { pair.input.checked = checked; });
				changed.forEach(function (pair) {
					pair.input.dispatchEvent(new Event("input", {bubbles: true}));
					pair.input.dispatchEvent(new Event("change", {bubbles: true}));
				});
			});
			refresh();
			groups.quick_add.unshift(field);
		}
		Array.prototype.slice.call(container.children).forEach(function (node) {
			if (node.classList.contains("mobishop-settings-section-title") &&
				!node.classList.contains("mobishop-settings-section-title--section_layout")) node.remove();
		});
		var sectionLayout = container.querySelector(":scope > .mobishop-settings-section-title--section_layout");
		Object.keys(groups).forEach(function (section) {
			var controls = groups[section];
			if (!controls.length) return;
			var heading = document.createElement("div");
			heading.className = "mobishop-settings-section-title mobishop-settings-section-title--" + section;
			heading.textContent = labels[section];
			container.insertBefore(heading, sectionLayout);
			controls.sort(function (left, right) {
				return Number(!left.querySelector('input[type="checkbox"]')) -
					Number(!right.querySelector('input[type="checkbox"]'));
			}).forEach(function (field) { container.insertBefore(field, sectionLayout); });
		});
	}

	function enhanceBooleanToggles(root) {
		var selector = '.mobishop-page-fields input[type="checkbox"],.mobishop-builder-settings-content input[type="checkbox"],.mobishop-category-settings input[type="checkbox"],.mobishop-category-general-fields input[type="checkbox"]';
		var inputs = [];
		if (root.matches && root.matches(selector)) { inputs.push(root); }
		Array.prototype.push.apply(inputs, root.querySelectorAll(selector));
		inputs.forEach(function (input) {
			if (input.closest(".mobishop-page-master-toggle,.mobishop-builder-switch") || input.dataset.mobishopBooleanEnhanced === "1") { return; }
			var label = input.closest("label");
			if (!label && input.closest('.mobishop-page-card[data-element="related_products"]')) {
				var field = input.closest(".mobishop-page-field");
				if (!field) return;
				var title = field.querySelector("label");
				if (title && !input.hasAttribute("aria-label")) input.setAttribute("aria-label", title.textContent.trim());
				label = input.ownerDocument.createElement("label");
				label.className = "mobishop-page-toggle";
				input.before(label);
			}
			if (!label) { return; }
			input.dataset.mobishopBooleanEnhanced = "1";
			label.classList.add("mobishop-unified-boolean");
			var control = document.createElement("span");
			control.className = "mobishop-unified-boolean__control";
			label.appendChild(control);
			control.appendChild(input);
			var state = document.createElement("span");
			state.className = "mobishop-unified-boolean__state";
			state.setAttribute("aria-hidden", "true");
			control.appendChild(state);
		});
	}

	function updateRange(input) {
		var min = Number(input.min || 0);
		var max = Number(input.max || 100);
		var value = Number(input.value || min);
		var progress = max > min ? Math.max(0, Math.min(100, ((value - min) / (max - min)) * 100)) : 0;
		input.style.setProperty("--mobishop-range-progress", progress + "%");
	}

	function updateRanges(root) {
		if (root.matches && root.matches('input[type="range"]')) { updateRange(root); }
		root.querySelectorAll('input[type="range"]').forEach(updateRange);
	}

	function enhanceProductPositions(root) {
		root.querySelectorAll('select[name$="[quick_add_position]"],select[name$="[product_wishlist_position]"]').forEach(function (select) {
			if (select.dataset.mobishopPositionEnhanced === "1") { return; }
			select.dataset.mobishopPositionEnhanced = "1";
			select.hidden = true;
			var picker = document.createElement("div");
			picker.className = "mobishop-product-position";
			picker.innerHTML = '<div class="mobishop-product-position__image" aria-hidden="true"></div>';
			Array.prototype.forEach.call(select.options, function (option) {
				var label = document.createElement("label");
				label.className = "is-" + option.value;
				label.title = option.textContent;
				var input = document.createElement("input");
				input.type = "radio";
				input.name = select.name + "_visual";
				input.checked = option.value === select.value;
				input.addEventListener("change", function () {
					if (!input.checked) { return; }
					select.value = option.value;
					select.dispatchEvent(new Event("change", { bubbles: true }));
					select.dispatchEvent(new Event("input", { bubbles: true }));
				});
				label.appendChild(input);
				label.appendChild(document.createElement("span"));
				picker.appendChild(label);
			});
			select.insertAdjacentElement("afterend", picker);
		});
	}

	var globalListenersInstalled = false;
	function bootSettingsSections() {
		sectionAll(document);
		if (globalListenersInstalled) { return; }
		globalListenersInstalled = true;
		document.addEventListener("click", function (event) {
			var button = event.target.closest && event.target.closest("[data-apply-product-settings]");
			if (!button) { return; }
			event.preventDefault();
			applyProductSettings(button);
		});
		document.addEventListener("input", function (event) { if (event.target.matches && event.target.matches('input[type="range"]')) { updateRange(event.target); } });
		if (window.MutationObserver) {
			new MutationObserver(function (records) { records.forEach(function (record) {
				record.addedNodes.forEach(function (node) { if (node.nodeType === 1) { sectionAll(node); } });
				var target = record.target.nodeType === 1 ? record.target : record.target.parentElement;
				var container = target && target.closest('.mobishop-builder-settings-content');
				if (container && container.dataset.mobishopSectioned === '1') { compactHomeProductGrid(container); groupArrowControls(container); groupViewAllControls(container); }
			}); }).observe(document.body, { childList: true, subtree: true });
		}
	}

	document.addEventListener("DOMContentLoaded", bootSettingsSections);
	document.addEventListener("mobishop:cms-page-ready", bootSettingsSections);
	if (document.readyState !== "loading") {
		bootSettingsSections();
	}
}());

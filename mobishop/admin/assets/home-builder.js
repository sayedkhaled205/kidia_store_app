(function () {
	"use strict";

	function refreshUnifiedProducts(scope) {
		function refreshCategorySource(card) {
			function control(key) { return card.querySelector('[name$="[settings][' + key + ']"]'); }
			var source = control('source'), category = control('category_id');
			var sourceField = source && source.closest('.mobishop-builder-field');
			var categoryField = category && category.closest('.mobishop-builder-field');
			if (!sourceField || !categoryField) return;
			var choices = typeof actionChoices !== 'undefined' && actionChoices.category || [];
			var catalog = new Map();
			choices.forEach(function (item) {
				var id = String(item.value == null ? item.id : item.value);
				var parent = /^(0|[1-9][0-9]*)$/.test(String(item.parent)) && Number.isSafeInteger(Number(item.parent)) ? Number(item.parent) : null;
				if (/^[1-9][0-9]*$/.test(id) && Number.isSafeInteger(Number(id))) catalog.set(id, {id:id, label:String(item.label || item.name || id), parent:parent});
			});
			function caption(item) {
				var parts = [item.label], seen = new Set([item.id]), parent = catalog.get(String(item.parent));
				// The central editor already supplies a breadcrumb; WordPress supplies individual names.
				if (item.label.indexOf(' / ') !== -1) return item.label;
				while (parent && !seen.has(parent.id)) { seen.add(parent.id); parts.unshift(parent.label); parent = catalog.get(String(parent.parent)); }
				return parts.join(' / ');
			}
			var sourceChoice = sourceField.querySelector('[data-grid-source-choice]');
			if (!sourceChoice) {
				sourceChoice = card.ownerDocument.createElement('select');
				sourceChoice.dataset.gridSourceChoice = '1'; sourceChoice.setAttribute('aria-label', 'Product source');
				source.insertAdjacentElement('afterend', sourceChoice);
			}
			var categoryChoice = categoryField.querySelector('[data-grid-category-choice]');
			if (!categoryChoice) {
				categoryChoice = card.ownerDocument.createElement('select'); categoryChoice.dataset.gridCategoryChoice = '1';
				category.insertAdjacentElement('afterend', categoryChoice);
			}
			// Only the original canonical controls are submitted. Friendly source modes never enter saved data.
			source.hidden = true; source.style.setProperty('display', 'none', 'important'); source.tabIndex = -1;
			category.type = 'hidden'; category.setCustomValidity('');
			var sourceOptions = Array.from(source.options).map(function (option) { return [option.value,option.textContent]; });
			var sourceSignature = JSON.stringify(sourceOptions);
			var selected = String(category.value || ''), selectedItem = catalog.get(selected);
			var mode = source.value === 'category'
				? (selectedItem && selectedItem.parent !== null ? (selectedItem.parent > 0 ? 'subcategory' : 'category') : (sourceChoice.value === 'subcategory' ? 'subcategory' : 'category'))
				: source.value;
			if (sourceChoice.dataset.optionsSignature !== sourceSignature) {
				sourceChoice.replaceChildren();
				sourceOptions.forEach(function (option) {
					sourceChoice.add(new Option(option[0] === 'category' ? 'Specific category' : option[1], option[0]));
					if (option[0] === 'category') sourceChoice.add(new Option('Specific subcategory', 'subcategory'));
				});
				sourceChoice.dataset.optionsSignature = sourceSignature;
			}
			sourceChoice.value = mode;
			// cloneNode otherwise restores a select's original selected option instead of its current value.
			var savedSource = source.value;
			Array.from(source.options).forEach(function (option) { var selectedOption = option.value === savedSource; if (option.defaultSelected !== selectedOption) option.defaultSelected = selectedOption; });
			source.value = savedSource;
			var categoryMode = source.value === 'category', subcategory = mode === 'subcategory';
			var options = Array.from(catalog.values()).filter(function (item) { return subcategory ? item.parent > 0 : item.parent === 0 || item.parent === null; })
				.map(function (item) { return [item.id, caption(item)]; });
			if (selected && selected !== '0' && !options.some(function (item) { return item[0] === selected; })) {
				options.push([selected, selectedItem ? caption(selectedItem) : 'Current selection (#' + selected + ')']);
			}
			var categorySignature = JSON.stringify([subcategory,options]);
			if (categoryChoice.dataset.optionsSignature !== categorySignature) {
				categoryChoice.replaceChildren(new Option(subcategory ? 'Choose a subcategory' : 'Choose a category', ''));
				options.forEach(function (item) { categoryChoice.add(new Option(item[1],item[0])); });
				categoryChoice.dataset.optionsSignature = categorySignature;
			}
			categoryChoice.value = selected === '0' ? '' : selected;
			categoryChoice.setAttribute('aria-label', subcategory ? 'Subcategory' : 'Category');
			var categoryLabel = categoryField.querySelector('label');
			var categoryCaption = subcategory ? 'Subcategory' : 'Category';
			if (categoryLabel && categoryLabel.textContent !== categoryCaption) categoryLabel.textContent = categoryCaption;
			var enabled = Array.from(card.querySelectorAll('input[type="checkbox"][name]')).find(function (input) { return /^blocks\[[^\]]+\]\[enabled\]$/.test(input.name); });
			var status = card.querySelector('.mobishop-block-status-select') || card.querySelector('.mobishop-block-status');
			var active = (!enabled || enabled.checked) && (!status || status.value === 'published');
			categoryChoice.disabled = !categoryMode; categoryChoice.required = active && categoryMode;
			var max = Number(category.getAttribute('max')) || Number.MAX_SAFE_INTEGER;
			var valid = /^[1-9][0-9]*$/.test(selected) && Number.isSafeInteger(Number(selected)) && Number(selected) <= max;
			categoryChoice.setCustomValidity(categoryChoice.required && !valid ? 'Choose a category or subcategory.' : '');
			categoryField.hidden = !categoryMode;
			if (categoryMode) categoryField.style.removeProperty('display'); else categoryField.style.setProperty('display', 'none', 'important');
			var bound = refreshUnifiedProducts.categoryControls || (refreshUnifiedProducts.categoryControls = new WeakSet());
			if (!bound.has(sourceChoice)) {
				bound.add(sourceChoice);
				sourceChoice.addEventListener('change', function () {
					var choice = sourceChoice.value;
					source.value = choice === 'subcategory' ? 'category' : choice;
					var currentChoices = typeof actionChoices !== 'undefined' && actionChoices.category || [];
					var current = currentChoices.find(function (item) { return String(item.value == null ? item.id : item.value) === String(category.value); });
					var parentKnown = current && /^(0|[1-9][0-9]*)$/.test(String(current.parent)) && Number.isSafeInteger(Number(current.parent));
					if ((choice === 'category' || choice === 'subcategory') && parentKnown && (Number(current.parent) > 0) !== (choice === 'subcategory')) category.value = '';
					source.dispatchEvent(new Event('input', {bubbles:true})); source.dispatchEvent(new Event('change', {bubbles:true}));
					refreshUnifiedProducts(card);
				});
			}
			if (!bound.has(categoryChoice)) {
				bound.add(categoryChoice);
				categoryChoice.addEventListener('change', function () {
					category.value = categoryChoice.value;
					category.dispatchEvent(new Event('input', {bubbles:true})); category.dispatchEvent(new Event('change', {bubbles:true}));
					refreshUnifiedProducts(card);
				});
			}
			var brand = control('brand_id'), brandField = brand && brand.closest('.mobishop-builder-field');
			if (brandField) {
				var brandChoice = brandField.querySelector('[data-grid-brand-choice]');
				if (!brandChoice) {
					brandChoice = card.ownerDocument.createElement('select'); brandChoice.dataset.gridBrandChoice = '1';
					brandChoice.setAttribute('aria-label', 'Brand'); brand.insertAdjacentElement('afterend', brandChoice);
				}
				brand.type = 'hidden'; brand.setCustomValidity('');
				var brands = new Map();
				(typeof actionChoices !== 'undefined' && actionChoices.brand || []).forEach(function (item) {
					var id = String(item.value == null ? item.id : item.value), label = String(item.label || item.name || '');
					if (/^[1-9][0-9]*$/.test(id) && Number.isSafeInteger(Number(id)) && label.trim()) brands.set(id, label);
				});
				var brandId = String(brand.value || ''), brandMode = source.value === 'brand';
				var brandOptions = Array.from(brands.entries());
				if (brandId && brandId !== '0' && !brands.has(brandId)) brandOptions.push([brandId, 'Current selection (#' + brandId + ')']);
				var brandSignature = JSON.stringify(brandOptions);
				if (brandChoice.dataset.optionsSignature !== brandSignature) {
					brandChoice.replaceChildren(new Option('Choose a brand', ''));
					brandOptions.forEach(function (item) { brandChoice.add(new Option(item[1], item[0])); });
					brandChoice.dataset.optionsSignature = brandSignature;
				}
				brandChoice.value = brandId === '0' ? '' : brandId;
				var platform = card.ownerDocument.documentElement.dataset.mobishopPlatform || (typeof config !== 'undefined' && config.platform) || 'woocommerce';
				var supportsBrands = platform === 'woocommerce';
				Array.from(sourceChoice.options).forEach(function (option) { if (option.value === 'brand') option.disabled = !supportsBrands || brands.size === 0; });
				brandChoice.disabled = !brandMode; brandChoice.required = active && brandMode;
				var brandMax = Number(brand.getAttribute('max')) || Number.MAX_SAFE_INTEGER;
				var brandValid = supportsBrands && /^[1-9][0-9]*$/.test(brandId) && Number.isSafeInteger(Number(brandId)) && Number(brandId) <= brandMax && brands.has(brandId);
				brandChoice.setCustomValidity(brandChoice.required && !brandValid ? 'Choose an available brand.' : '');
				brandField.hidden = !brandMode;
				if (brandMode) brandField.style.removeProperty('display'); else brandField.style.setProperty('display', 'none', 'important');
				if (!bound.has(brandChoice)) {
					bound.add(brandChoice);
					brandChoice.addEventListener('change', function () {
						brand.value = brandChoice.value;
						brand.dispatchEvent(new Event('input', {bubbles:true})); brand.dispatchEvent(new Event('change', {bubbles:true}));
						refreshUnifiedProducts(card);
					});
				}
			}
		}
		var categoryDocument = scope.ownerDocument || scope;
		var categoryDocuments = refreshUnifiedProducts.categoryDocuments || (refreshUnifiedProducts.categoryDocuments = new WeakSet());
		if (!categoryDocuments.has(categoryDocument)) {
			categoryDocuments.add(categoryDocument);
			categoryDocument.addEventListener('mobishop:action-choices', function () { refreshUnifiedProducts(categoryDocument); });
		}
		var legacy = Array.from(scope.querySelectorAll('.mobishop-builder-block[data-type="product_carousel"]'));
		if (scope.matches && scope.matches('.mobishop-builder-block[data-type="product_carousel"]')) legacy.unshift(scope);
		legacy.forEach(function (card) {
			var content = card.querySelector('.mobishop-builder-settings-content');
			if (!content) return;
			var bound = refreshUnifiedProducts.conversions || (refreshUnifiedProducts.conversions = new WeakSet());
			var button = card.querySelector('[data-convert-product-grid]');
			if (button && bound.has(button)) return;
			if (!button) button = card.ownerDocument.createElement('button');
			button.type = 'button'; button.className = 'button mobishop-convert-products';
			button.dataset.convertProductGrid = 'true'; button.textContent = 'Convert to Product Grid';
			if (!button.parentElement) content.prepend(button);
			bound.add(button);
			button.addEventListener('click', function () {
				var type = card.querySelector('.mobishop-block-type');
				var source = card.querySelector('[name$="[settings][source]"]');
				var template = card.ownerDocument.getElementById('tmpl-mobishop-block-product_grid');
				if (!type || !source || !template) return;
				var holder = card.ownerDocument.createElement('div'); holder.innerHTML = template.innerHTML;
				var prefix = source.name.replace(/\[source\]$/, '');
				['layout', 'columns'].forEach(function (key) {
					if (card.querySelector('[name$="[settings][' + key + ']"]')) return;
					var control = holder.querySelector('[name$="[settings][' + key + ']"]');
					var field = control.closest('.mobishop-builder-field').cloneNode(true);
					var inserted = field.querySelector('input,select'); inserted.name = prefix + '[' + key + ']';
					inserted.value = key === 'layout' ? 'grid' : '2'; content.appendChild(field);
				});
				// Use a new library reference; never overwrite an existing grid with a matching ID.
				var libraryId = 'grid_' + (globalThis.crypto && globalThis.crypto.randomUUID ? globalThis.crypto.randomUUID().replace(/-/g, '') : Date.now().toString(36) + Math.random().toString(36).slice(2));
				var library = card.querySelector('.mobishop-block-library-id');
				var sourceLibrary = card.querySelector('.mobishop-block-source-library-id');
				var intent = card.querySelector('.mobishop-block-create-intent');
				if (library) library.value = libraryId;
				if (sourceLibrary) sourceLibrary.value = '';
				if (intent) intent.value = '1';
				card.dataset.libraryId = libraryId; card.dataset.type = 'product_grid'; card.dataset.label = 'Product Grid';
				type.value = 'product_grid';
				if (source.value === 'sale') {
					var sale = source.querySelector('option[value="sale"]'); if (sale) sale.value = 'on_sale';
					source.value = 'on_sale';
				}
				var edit = card.querySelector('.mobishop-edit-library-item');
				if (edit) { edit.dataset.libraryId = libraryId; edit.dataset.type = 'product_grid'; }
				button.remove(); refreshUnifiedProducts(card);
				type.dispatchEvent(new Event('change', { bubbles: true }));
			});
		});
		var cards = Array.from(scope.querySelectorAll('.mobishop-builder-block[data-type="product_grid"]'));
		if (scope.matches && scope.matches('.mobishop-builder-block[data-type="product_grid"]')) cards.unshift(scope);
		else if (scope.closest) { var parentCard = scope.closest('.mobishop-builder-block[data-type="product_grid"]'); if (parentCard) cards.unshift(parentCard); }
		var mounted = refreshUnifiedProducts.mounted || (refreshUnifiedProducts.mounted = new WeakSet());
		cards.forEach(function (card) {
			function input(key) { return card.querySelector('[name$="[settings][' + key + ']"]'); }
			var layout = input('layout'), content = card.querySelector('.mobishop-builder-settings-content');
			if (!layout || !content) return;
			if (!mounted.has(card)) {
				mounted.add(card);
				var limit = input('limit');
				if (limit && limit.tagName !== 'SELECT') {
					var count = card.ownerDocument.createElement('select'); count.name = limit.name; count.setAttribute('aria-label', 'Products count');
					['all'].concat(Array.from({length:50},function (_,i) { return String(i+1); })).forEach(function (value) { count.add(new Option(value === 'all' ? 'All products' : value, value)); });
					if (!Array.from(count.options).some(function (o) { return o.value === limit.value; })) count.add(new Option(limit.value,limit.value));
					count.value = limit.value; limit.replaceWith(count);
				}
				var source = input('source'), latest = source && source.querySelector('option[value="latest"]');
				if (latest) latest.textContent = 'New arrivals / Latest products';
				(input('products_per_page') ? ['item_width'] : ['item_width','image_ratio']).forEach(function (key) { var number = input(key); if (number) number.step = 'any'; });
				// Keep Product Grid controls in their original fields and sections.
				card.addEventListener('change', function () { refreshUnifiedProducts(card); });
			}
			refreshCategorySource(card);
			// Navigation belongs to this Home row; keep hidden values when switching layouts.
			var arrows = card.querySelector('input[type="checkbox"][name$="[settings][show_arrows]"]');
			['show_arrows','arrow_style','arrow_position','arrow_placement','arrow_gap','arrow_size','arrow_color','arrow_background'].forEach(function (key) {
				var control = key === 'show_arrows' ? arrows : input(key);
				var field = control && control.closest('.mobishop-builder-field');
				if (!field) return;
				var visible = (layout.value === 'carousel' && (key === 'show_arrows' || !!(arrows && arrows.checked)) && (key !== 'arrow_gap' || !!(input('arrow_placement') && input('arrow_placement').value === 'outside'))) || Boolean(field.querySelector(':invalid'));
				field.hidden = !visible;
				if (visible) field.style.removeProperty('display'); else field.style.setProperty('display','none','important');
			});
			var arrowRow = card.querySelector('.mobishop-carousel-arrow-row');
			if (arrowRow) arrowRow.hidden = !Array.from(arrowRow.children).some(function (field) { return !field.hidden; });
			var viewAll = card.querySelector('input[type="checkbox"][name$="[settings][show_view_all]"]');
			var viewAllControls = card.querySelector('.mobishop-product-view-all-controls');
			if (viewAllControls && viewAll) viewAllControls.hidden = !viewAll.checked;
			var countControl = input('limit');
			if (countControl) {
				countControl.required = true;
				countControl.setCustomValidity(/^(all|[1-9]|[1-4][0-9]|50)$/.test(countControl.value) ? '' : 'Choose All products or a count from 1 to 50.');
			}
			[['columns',layout.value !== 'carousel'],['item_width',layout.value === 'carousel']].forEach(function (pair) {
				var control = input(pair[0]), field = control && control.closest('.mobishop-builder-field');
				if (!field) return;
				control.required = true;
				var visible = pair[1] || !control.validity.valid;
				field.hidden = !visible;
				if (visible) field.style.removeProperty('display'); else field.style.setProperty('display','none','important');
			});

		});
	}

	function refreshQuickLinkNavigation(scope) {
		refreshUnifiedProducts(scope);
		var mounted = refreshQuickLinkNavigation.mounted || (refreshQuickLinkNavigation.mounted = new WeakSet());
		var cards = Array.from(scope.querySelectorAll('.mobishop-builder-block[data-type="quick_links"]'));
		if (scope.matches && scope.matches('.mobishop-builder-block[data-type="quick_links"]')) cards.unshift(scope);
		cards.forEach(function (card) {
			var section = card.querySelector('[data-quick-carousel-controls]');
			if (!section) return;
			if (!mounted.has(card)) {
				mounted.add(card);
				card.addEventListener('change', function () { refreshQuickLinkNavigation(card); });
			}
			function field(key) { return card.querySelector('[name$="[settings][' + key + ']"]'); }
			function show(element, visible) {
				visible = visible || Boolean(element.querySelector(':invalid'));
				element.hidden = !visible;
				if (visible) element.style.removeProperty('display');
				else element.style.setProperty('display', 'none', 'important');
			}
			show(section, field('layout').value === 'carousel');
			card.querySelectorAll('[data-quick-arrow-field]').forEach(function (element) {
				var sharedDotsColor = element.querySelector('[name$="[settings][arrow_color]"]') && field('show_dots').checked;
				var isGap = element.querySelector('[name$="[settings][arrow_gap]"]');
                show(element, field('layout').value === 'carousel' && ((field('show_arrows').checked && (!isGap || !!(field('arrow_placement') && field('arrow_placement').value === 'outside'))) || sharedDotsColor));
			});
			var arrowRow = card.querySelector('.mobishop-carousel-arrow-row');
			if (arrowRow) show(arrowRow, field('layout').value === 'carousel');
			section.querySelectorAll('[data-quick-autoplay-field]').forEach(function (element) { show(element, field('auto_play').checked); });
		});
	}

	var builder = document.getElementById("mobishop-home-builder");
	var form = document.getElementById("mobishop-home-builder-form");

	if (!builder || !form) {
		return;
	}

	window.mobishopHomeBuilderBooted = true;

	var config = window.mobishopHomeBuilder || {};
	var labels = config.labels || {};
	var picker = document.getElementById("mobishop-element-picker");
	var searchInput = document.getElementById("mobishop-element-picker-search");
	var blocksPayload = document.getElementById("mobishop-home-builder-payload");
	var previewContent = document.getElementById("mobishop-preview-content");
	var phoneScreen = document.querySelector(".mobishop-preview__screen");
	var actionChoices = config.actionChoices || {};
	document.addEventListener('mobishop:action-choices', function (event) { actionChoices = event.detail || {}; refreshActionValueControls(builder); refreshQuickLinkNavigation(builder); });
	var draggedBlock = null;
	var dragPreview = null;
	var activeInsertionBlock = null;
	var previewBlocksById = {};
	var previewBlocksByType = {};
	var previewCollapseProgress = 0;

	document.addEventListener("click", function (event) {
		if (event.target.closest("#mobishop-add-element")) {
			openPicker();
			return;
		}
		if (event.target.closest("#mobishop-collapse-all")) {
			collapseAll(true);
			return;
		}
		if (event.target.closest("#mobishop-expand-all")) {
			collapseAll(false);
			return;
		}
	});

	function actionValueField(typeField) {
		var expectedName = String(typeField && typeField.name || "").replace(/\[action_type\]$/, "[action_value]");
		var fields;
		var match = null;

		if (!expectedName) {
			return null;
		}

		fields = builder.querySelectorAll('[name$="[action_value]"]');
		toArray(fields).some(function (field) {
			if (field.name === expectedName) {
				match = field;
				return true;
			}
			return false;
		});
		return match;
	}

	var actionValueControls = new WeakSet();
	function makeActionValueControl(typeField, explicitTypeChange) {
		explicitTypeChange = explicitTypeChange === true;
		var current = actionValueField(typeField);
		var field = current ? current.closest(".mobishop-builder-field") : null;
		var actionType = String(typeField && typeField.value || "");
		var choices = actionChoices[actionType] || [];
		var replacement;
		var selectedValue;
		var label;

		if (!current || !field) {
			return;
		}

		// Hydration sets the actual control value, including an intentional empty value.
		selectedValue = explicitTypeChange ? "" : String(current.value || (!actionValueControls.has(current) ? current.dataset.savedValue : "") || "");
		if (explicitTypeChange) { current.value = ""; current.dataset.savedValue = ""; }
		if (actionType === "collection" && selectedValue === "on_sale") {
			actionType = "on_sale";
			typeField.value = "on_sale";
		}
		if (!toArray(typeField.options).some(function (option) { return option.value === "on_sale"; })) {
			typeField.appendChild(new Option(labels.onSaleProducts || "Products on sale", "on_sale"));
		}
		if (actionType === "on_sale") {
			typeField.value = "on_sale";
		}
		label = field.querySelector("label");
		if (label) {
			label.textContent = actionType === "product" ? (labels.productId || "Product ID") : (labels.actionValue || "Action Value");
		}
		field.hidden = actionType === "" || actionType === "brands" || actionType === "on_sale" || actionType === "support";
		current.disabled = field.hidden; actionValueControls.add(current);
		if (field.hidden) {
			current.dataset.savedValue = selectedValue;
			return;
		}

		if (actionType === "product" || actionType === "category" || actionType === "collection" || actionType === "brand") {
			replacement = document.createElement("select");
			replacement.appendChild(new Option(labels.chooseDestination || "Choose destination", ""));
			choices.forEach(function (choice) {
				replacement.appendChild(new Option(String(choice.label || choice.value || ""), String(choice.value || "")));
			});
			if (selectedValue && !choices.some(function (choice) { return String(choice.value || "") === selectedValue; })) {
				replacement.appendChild(new Option((labels.currentDestination || "Current") + ": " + selectedValue, selectedValue));
			}
			replacement.value = selectedValue;
		} else {
			replacement = document.createElement("input");
			replacement.type = actionType === "external" ? "url" : "search";
			replacement.value = selectedValue;
			replacement.placeholder = actionType === "external"
				? (labels.externalUrl || "https://example.com")
				: (labels.searchTerm || "Search term");
		}

		replacement.name = current.name;
		replacement.className = current.className;
		replacement.dataset.savedValue = selectedValue;
		actionValueControls.add(replacement);
		current.replaceWith(replacement);
	}

	function refreshActionValueControls(root) {
		toArray((root || builder).querySelectorAll('[name$="[action_type]"]')).forEach(makeActionValueControl);
	}

	function toArray(collection) {
		return Array.prototype.slice.call(collection || []);
	}

	function replaceEvery(value, search, replacement) {
		return String(value).split(search).join(replacement);
	}

	function getBlocks() {
		return toArray(builder.querySelectorAll(".mobishop-builder-block"));
	}

	function generateId(type) {
		return type + "_" + Date.now().toString(36) + "_" + Math.random().toString(36).slice(2, 8);
	}

	function markDirty() {
		form.dispatchEvent(new window.CustomEvent("mobishop:dirty", { bubbles: true }));
	}

	function updateIndexes() {
		getBlocks().forEach(function (block, index) {
			toArray(block.querySelectorAll('[name^="blocks["]')).forEach(function (input) {
				input.name = input.name.replace(/blocks\[[^\]]+\]/, "blocks[" + index + "]");
			});

			var orderInput = block.querySelector(".mobishop-block-order");
			if (orderInput) {
				orderInput.value = String(index + 1);
			}

			reindexHeroItems(block);
			reindexRepeatableItems(block);
		});
	}

	function settingPath(name) {
		var match = String(name || "").match(/^blocks\[[^\]]+\]\[settings\]((?:\[[^\]]*\])+)$/);
		var path = [];
		var part;
		var pattern;

		if (!match) {
			return path;
		}

		pattern = /\[([^\]]*)\]/g;
		while ((part = pattern.exec(match[1])) !== null) {
			path.push(part[1]);
		}

		return path;
	}

	function assignSetting(root, path, value) {
		var cursor = root;

		path.forEach(function (key, index) {
			var last = index === path.length - 1;
			var nextKey = path[index + 1];

			if (last) {
				if (key === "" && Array.isArray(cursor)) {
					cursor.push(value);
				} else if (Object.prototype.hasOwnProperty.call(cursor, key)) {
					cursor[key] = value; // Only [] appends; repeated scalar controls keep the final form value.
				} else {
					cursor[key] = value;
				}
				return;
			}

			if (!Object.prototype.hasOwnProperty.call(cursor, key)) {
				cursor[key] = /^\d+$/.test(nextKey) || nextKey === "" ? [] : {};
			}

			cursor = cursor[key];
		});
	}

	function serializeBlocks() {
		return getBlocks().map(function (block, index) {
			function value(selector) {
				var field = block.querySelector(selector);
				return field ? field.value || "" : "";
			}

			var enabled = block.querySelector('input[name$="[enabled]"]');
			var settings = {};

			toArray(block.querySelectorAll('[name*="[settings]"]')).forEach(function (input) {
				var tagName = String(input.tagName || "").toLowerCase();
				var inputType = String(input.type || "").toLowerCase();
				var path;
				var serializedValue;

				if (tagName !== "input" && tagName !== "select" && tagName !== "textarea") {
					return;
				}

				if (inputType === "radio" && !input.checked) {
					return;
				}

				path = settingPath(input.name);
				if (!path.length) {
					return;
				}

				serializedValue = inputType === "checkbox" && !input.checked ? "" : input.value;
				assignSetting(settings, path, serializedValue);
			});

			// "Products on sale" is a friendly Builder action backed by the existing
			// collection route, keeping old app versions and saved layouts compatible.
			if (settings.action_type === "on_sale") {
				settings.action_type = "collection";
				settings.action_value = "on_sale";
			}

			return {
				id: value(".mobishop-block-id"),
				library_id: value(".mobishop-block-library-id"),
				source_library_id: value(".mobishop-block-source-library-id"),
				create_intent: value(".mobishop-block-create-intent"),
				type: value(".mobishop-block-type"),
				name: value(".mobishop-block-name-input"),
				enabled: enabled && enabled.checked ? "1" : "",
				status: value(".mobishop-block-status"),
				order: index + 1,
				settings: settings
			};
		});
	}

	function encodePayload(value) {
		try {
			return window.btoa(unescape(encodeURIComponent(value)));
		} catch (error) {
			return value;
		}
	}

	function escapeHtml(value) {
		return String(value === null || typeof value === "undefined" ? "" : value).replace(/[&<>"']/g, function (character) {
			return {
				"&": "&amp;",
				"<": "&lt;",
				">": "&gt;",
				'"': "&quot;",
				"'": "&#039;"
			}[character];
		});
	}

	function safeImage(value) {
		var url = String(value === null || typeof value === "undefined" ? "" : value).trim();
		return /^https?:\/\//i.test(url) ? escapeHtml(url) : "";
	}

	function safeColor(value, fallback) {
		var color = String(value || "").trim();
		return /^#[0-9a-f]{3,8}$/i.test(color) ? color : fallback;
	}

	function numberInRange(value, fallback, minimum, maximum) {
		var number = Number(value);
		if (!isFinite(number)) {
			number = fallback;
		}
		return Math.max(minimum, Math.min(maximum, number));
	}

	function valueFromSettings(settings, runtimeData, key, fallback) {
		if (Object.prototype.hasOwnProperty.call(settings, key)) {
			return settings[key];
		}

		if (runtimeData && Object.prototype.hasOwnProperty.call(runtimeData, key)) {
			return runtimeData[key];
		}

		return fallback;
	}

	function blockHeading(settings, fallback, runtimeData) {
		var title = escapeHtml(valueFromSettings(settings, runtimeData, "title", fallback) || "");
		var subtitle = escapeHtml(valueFromSettings(settings, runtimeData, "subtitle", "") || "");
		var showViewAll = valueFromSettings(settings, runtimeData, "show_view_all", "");
		var viewAllLabel = escapeHtml(valueFromSettings(settings, runtimeData, "view_all_label", "عرض الكل") || "عرض الكل");

		if (!title && !subtitle) {
			return "";
		}

		return '<div class="mobishop-preview-section-heading"><div><strong>' + title + "</strong>" + (subtitle ? "<small>" + subtitle + "</small>" : "") + "</div>" + (showViewAll ? "<span>" + viewAllLabel + " ‹</span>" : "") + "</div>";
	}

	function sampleCards(count, className, label) {
		var cards = [];
		var index;
		for (index = 0; index < count; index += 1) {
			cards.push('<div class="' + className + '"><span class="mobishop-preview-sample-image"></span>' + (label ? "<strong>" + escapeHtml(label) + "</strong>" : "") + "</div>");
		}
		return cards.join("");
	}

	function registerPreviewBlocks(blocks) {
		previewBlocksById = {};
		previewBlocksByType = {};

		if (!Array.isArray(blocks)) {
			return;
		}

		blocks.forEach(function (block) {
			var id;
			var type;

			if (!block || typeof block !== "object") {
				return;
			}

			id = String(block.id || "");
			type = String(block.type || "");

			if (id) {
				previewBlocksById[id] = block;
			}

			if (type) {
				if (!previewBlocksByType[type]) {
					previewBlocksByType[type] = [];
				}
				previewBlocksByType[type].push(block);
			}
		});
	}

	function runtimePreviewBlock(block) {
		var references = [block.id, block.library_id, block.source_library_id];
		var match = null;

		references.some(function (reference) {
			var candidate = previewBlocksById[String(reference || "")];
			if (candidate && candidate.type === block.type) {
				match = candidate;
				return true;
			}
			return false;
		});

		if (match) {
			return match;
		}

		return previewBlocksByType[block.type] && previewBlocksByType[block.type].length
			? previewBlocksByType[block.type][0]
			: null;
	}

	function runtimePreviewData(block) {
		var runtimeBlock = runtimePreviewBlock(block);
		return runtimeBlock && runtimeBlock.data && typeof runtimeBlock.data === "object"
			? runtimeBlock.data
			: {};
	}

	function limitedItems(items, limit, maximum) {
		var resolvedLimit = Math.round(numberInRange(limit, maximum, 1, maximum));
		return Array.isArray(items) ? items.slice(0, resolvedLimit) : [];
	}

	function renderCategoryCard(item, showName, settings) {
		var image = safeImage(item && item.image_url);
		var name = escapeHtml(item && item.name ? item.name : "Category");
		var radius = settings.image_shape === "circle" ? "50%" : (settings.image_shape === "square" ? "0" : "10px");

		return '<article class="mobishop-preview-category-card"><span class="mobishop-preview-category-card__image" style="width:' + numberInRange(settings.image_size, 78, 32, 160) + 'px;height:' + numberInRange(settings.image_size, 78, 32, 160) + 'px;border-radius:' + radius + '">' + (image ? '<img src="' + image + '" alt="' + name + '">' : '<span class="mobishop-preview-image-fallback"></span>') + "</span>" + (showName ? '<strong style="color:' + safeColor(settings.label_color, "#1F2933") + ';font-size:' + numberInRange(settings.label_size, 13, 10, 22) + 'px">' + name + "</strong>" : "") + "</article>";
	}

	function renderProductCard(item, settings) {
		var image = safeImage(item && item.image_url);
		var name = escapeHtml(item && item.name ? item.name : "Product");
		var price = escapeHtml(item && item.price !== null && typeof item.price !== "undefined" ? item.price : "");
		var regularPrice = escapeHtml(item && item.regular_price ? item.regular_price : "");
		var currency = escapeHtml(item && item.currency_symbol ? item.currency_symbol : "");
		var inStock = !item || item.in_stock !== false;
		var badge = escapeHtml(item && item.badge ? item.badge : "");
		var status = !inStock ? "نفد المخزون" : badge;
		var discounted = regularPrice && regularPrice !== price;
		var rating = Number(item && item.rating ? item.rating : 0);
		var style = settings && settings.card_style ? settings.card_style : "outlined";
		var outline = style === "outlined" ? "border:" + numberInRange(settings && settings.card_outline_width, 1, 0, 6) + "px solid " + safeColor(settings && settings.card_outline_color, "#2F806E") + ";" : "";
		var quickIcon = settings && settings.quick_add_icon_variant === "cart" ? "🛒" : settings && settings.quick_add_icon_variant === "basket" ? "🧺" : "🛍";
		var quickSize = numberInRange(settings && settings.quick_add_icon_size, 22, 10, 36);
		var quickShell = numberInRange(settings && settings.quick_add_background_size, 40, 10, 64);
		var quickBackground = settings && settings.quick_add_show_background === "" ? "transparent" : safeColor(settings && settings.quick_add_background_color, "#FFFFFF");
		var quickPosition = settings && settings.quick_add_position ? settings.quick_add_position : "bottom_end";
		var quickTop = quickPosition.indexOf("top_") === 0;
		var quickStart = quickPosition.slice(-6) === "_start";
		var quickStyle = 'style="width:' + quickShell + 'px;height:' + quickShell + 'px;font-size:' + quickSize + 'px;border-radius:' + numberInRange(settings && settings.quick_add_radius, 24, 0, 40) + 'px;background:' + quickBackground + ';color:' + safeColor(settings && settings.quick_add_icon_color, "#1F2933") + ';top:' + (quickTop ? '5px' : 'auto') + ';bottom:' + (quickTop ? 'auto' : '5px') + ';inset-inline-start:' + (quickStart ? '5px' : 'auto') + ';inset-inline-end:' + (quickStart ? 'auto' : '5px') + ';right:auto;left:auto"';
		var wishlistIcon = settings && settings.product_wishlist_icon_variant === "bookmark" ? "🔖" : "♡";
		var wishlistSize = numberInRange(settings && settings.product_wishlist_icon_size, 20, 10, 36);
		var wishlistShell = numberInRange(settings && settings.product_wishlist_background_size, 40, 20, 64);
		var wishlistPosition = settings && settings.product_wishlist_position ? settings.product_wishlist_position : "top_end";
		var wishlistTop = wishlistPosition.indexOf("top_") === 0;
		var wishlistStart = wishlistPosition.slice(-6) === "_start";
		var wishlistBackground = settings && settings.product_wishlist_show_background === "" ? "transparent" : safeColor(settings && settings.product_wishlist_background_color, "#FFFFFF");
		var wishlistStyle = 'style="width:' + wishlistShell + 'px;height:' + wishlistShell + 'px;font-size:' + wishlistSize + 'px;border-radius:' + numberInRange(settings && settings.product_wishlist_radius, 24, 0, 40) + 'px;background:' + wishlistBackground + ';color:' + safeColor(settings && settings.product_wishlist_icon_color, "#1F2933") + ';top:' + (wishlistTop ? '5px' : 'auto') + ';bottom:' + (wishlistTop ? 'auto' : '5px') + ';inset-inline-start:' + (wishlistStart ? '5px' : 'auto') + ';inset-inline-end:' + (wishlistStart ? 'auto' : '5px') + ';right:auto;left:auto"';

		return '<article class="mobishop-preview-product-card is-' + escapeHtml(style) + '" style="' + outline + 'border-radius:' + numberInRange(settings && settings.card_radius, 20, 0, 40) + 'px"><div class="mobishop-preview-product-card__image" style="aspect-ratio:' + numberInRange(settings && settings.image_ratio, 1, 0.6, 1.8) + '">' + (image ? '<img src="' + image + '" alt="' + name + '">' : '<span class="mobishop-preview-image-fallback"></span>') + (status && (!settings || settings.show_badge !== "") ? '<span class="mobishop-preview-product-card__badge' + (!inStock ? " is-out-of-stock" : "") + '">' + status + "</span>" : "") + (settings && settings.show_wishlist !== "" ? '<span class="mobishop-preview-product-card__wishlist is-' + escapeHtml(settings.product_wishlist_icon_style || "outline") + '" ' + wishlistStyle + '>' + wishlistIcon + '</span>' : "") + (inStock && (!settings || settings.quick_add_enabled !== "") ? '<span class="mobishop-preview-product-card__quick-add is-' + escapeHtml(settings && settings.quick_add_icon_style || "outline") + '" ' + quickStyle + '>' + quickIcon + '</span>' : "") + '</div><div class="mobishop-preview-product-card__body">' + (!settings || settings.show_name !== "" ? "<strong>" + name + "</strong>" : "") + (settings && settings.show_rating !== "" && rating > 0 ? '<span class="mobishop-preview-product-card__rating">★ ' + rating.toFixed(1) + "</span>" : "") + (!settings || settings.show_price !== "" ? '<div class="mobishop-preview-product-card__prices"><b>' + price + (currency ? " " + currency : "") + "</b>" + (discounted && (!settings || settings.show_regular_price !== "") ? "<del>" + regularPrice + (currency ? " " + currency : "") + "</del>" : "") + "</div>" : "") + "</div></article>";
	}

	function renderBrandCard(item, itemWidth, settings) {
		var image = safeImage(item && item.logo_url);
		var name = escapeHtml(item && item.name ? item.name : "Brand");
		var width = numberInRange(itemWidth, 92, 60, 180);
		var radius = settings.image_shape === "circle" ? "50%" : (settings.image_shape === "square" ? "0" : "12px");

		return '<article class="mobishop-preview-brand-card" style="--mobishop-preview-brand-width:' + width + 'px"><span class="mobishop-preview-brand-card__image" style="border-radius:' + radius + '">' + (image ? '<img src="' + image + '" alt="' + name + '">' : '<span class="mobishop-preview-image-fallback"></span>') + "</span>" + (settings.show_names === "" ? "" : "<strong>" + name + "</strong>") + "</article>";
	}

	function renderQuickLink(item, settings) {
		var image = safeImage(item && item.image_url);
		var label = escapeHtml(item && item.label ? item.label : "Link");
		var subtitle = escapeHtml(item && item.subtitle ? item.subtitle : "");
		var shape = settings.image_shape === "circle" ? "50%" : (settings.image_shape === "square" ? "0" : "12px");
		return '<article class="mobishop-preview-quick-link"><span style="width:' + numberInRange(settings.item_size, 78, 32, 160) + 'px;height:' + numberInRange(settings.item_size, 78, 32, 160) + 'px;border-radius:' + shape + '">' + (image ? '<img src="' + image + '" alt="' + label + '">' : '<span class="mobishop-preview-image-fallback"></span>') + "</span>" + (settings.show_labels === "" ? "" : '<strong style="color:' + safeColor(settings.label_color, "#1F2933") + ';font-size:' + numberInRange(settings.label_size, 13, 10, 22) + 'px">' + label + "</strong>" + (subtitle ? "<small>" + subtitle + "</small>" : "")) + "</article>";
	}

	function renderBannerTile(item, settings) {
		var image = safeImage(item && item.image_url);
		var title = escapeHtml(item && item.title ? item.title : "");
		var subtitle = escapeHtml(item && item.subtitle ? item.subtitle : "");
		var button = escapeHtml(item && item.button_label ? item.button_label : "");
		var overlay = numberInRange(settings.overlay_strength, 35, 0, 90) / 100;
		return '<article class="mobishop-preview-banner-tile" style="aspect-ratio:' + numberInRange(settings.aspect_ratio, 1, 0.45, 5) + ";border-radius:" + numberInRange(settings.border_radius, 16, 0, 48) + 'px">' + (image ? '<img src="' + image + '" alt="" style="object-fit:' + (settings.image_fit === "contain" ? "contain" : "cover") + '">' : '<span class="mobishop-preview-image-fallback"></span>') + ((title || subtitle || button) ? '<div style="background:linear-gradient(0deg,rgba(0,0,0,' + overlay + '),transparent);color:' + safeColor(settings.text_color, "#FFFFFF") + '"><strong>' + title + "</strong><small>" + subtitle + "</small>" + (button ? "<b>" + button + "</b>" : "") + "</div>" : "") + "</article>";
	}

	function previewIcon(type) {
		var drawing = {
			account: '<circle cx="12" cy="8" r="3"></circle><path d="M5.5 19c.8-3.2 3-4.8 6.5-4.8s5.7 1.6 6.5 4.8"></path>',
			search: '<circle cx="10.5" cy="10.5" r="5.5"></circle><path d="m15 15 4 4"></path>',
			wishlist: '<path d="M12 20s-7-4.3-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.7-7 10-7 10z"></path>',
			cart: '<path d="M6.5 8.5h11l1 11h-13z"></path><path d="M9 9V7a3 3 0 0 1 6 0v2"></path>'
		}[type] || "";

		return '<span class="mobishop-preview-header__icon" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false">' + drawing + "</svg></span>";
	}

	function renderAppHeader(settings, name) {
		var image = safeImage(settings.logo_url);
		var title = escapeHtml(settings.title || name || "MobiShop Store");
		var subtitle = escapeHtml(settings.subtitle || "");
		var iconStyle = 'style="width:' + numberInRange(settings.icon_size, 24, 16, 40) + 'px;height:' + numberInRange(settings.icon_size, 24, 16, 40) + 'px;border-radius:' + numberInRange(settings.icon_radius, 12, 0, 30) + 'px;background:' + safeColor(settings.icon_background, "#FFFFFF") + ';color:' + safeColor(settings.icon_color, "#1F2933") + '"';
		var styledIcon = function (type, color) {
			return previewIcon(type).replace('aria-hidden="true"', 'aria-hidden="true" ' + iconStyle.replace(safeColor(settings.icon_color, "#1F2933"), color || safeColor(settings.icon_color, "#1F2933")));
		};
		var icons = "";
		if (settings.show_account) {
			icons += '<span class="mobishop-preview-header__account is-' + escapeHtml(settings.account_style || "icon") + '" style="--account-icon-size:' + numberInRange(settings.account_icon_size, 24, 16, 40) + 'px">' + styledIcon("account") + (settings.show_account_label !== "" ? '<small>' + escapeHtml(settings.account_label || "Account") + '</small>' : "") + '</span>';
		}
		if (settings.show_wishlist) { icons += styledIcon("wishlist"); }
		if (settings.show_search && settings.search_style !== "bar") { icons += styledIcon("search", safeColor(settings.search_icon_color, "#5F6368")); }
		if (settings.show_cart) { icons += styledIcon("cart"); }
		var shadow = settings.shadow === "strong" ? "0 8px 18px rgba(31,41,51,.2)" : settings.shadow === "none" ? "none" : "0 3px 10px rgba(31,41,51,.12)";
		var identity = image ? '<img src="' + image + '" alt="" style="height:' + numberInRange(settings.logo_height, 38, 20, 80) + 'px">' : '<strong>' + title + '</strong>' + (subtitle ? '<small>' + subtitle + '</small>' : "");
		var search = settings.show_search && settings.search_style === "bar" ? '<span class="mobishop-preview-header__search" style="height:' + numberInRange(settings.search_height, 40, 32, 64) + 'px;border:' + numberInRange(settings.search_border_width, 0, 0, 6) + 'px solid ' + safeColor(settings.search_border_color, "#DDE3E8") + ';border-radius:' + numberInRange(settings.search_radius, 14, 0, 32) + 'px;background:' + safeColor(settings.search_background, "#F1F3F4") + ';color:' + safeColor(settings.search_text_color, "#5F6368") + '">' + styledIcon("search", safeColor(settings.search_icon_color, "#5F6368")) + escapeHtml(settings.search_placeholder || "Search products") + (settings.show_voice_search ? " ♪" : "") + '</span>' : "";
		return '<div class="mobishop-preview-header' + (settings.search_style === "bar" ? " has-search-bar" : "") + '" style="min-height:' + numberInRange(settings.height, 64, 48, 120) + 'px;padding-inline:' + numberInRange(settings.horizontal_padding, 12, 0, 32) + 'px;border-radius:' + numberInRange(settings.border_radius, 0, 0, 40) + 'px;color:' + safeColor(settings.title_color, "#1F2933") + ';background:' + safeColor(settings.background_color, "#FFFFFF") + ';box-shadow:' + shadow + '"><span class="mobishop-preview-header__identity">' + identity + '</span><span class="mobishop-preview-header__icons" style="gap:' + numberInRange(settings.icon_gap, 4, 0, 24) + 'px">' + icons + '</span>' + search + '</div>';
	}

	function renderBlock(block) {
		if (block.type === 'product_grid' && block.settings && block.settings.layout === 'carousel') {
			return renderBlock(Object.assign({}, block, {type:'product_carousel'}));
		}
		var settings = block.settings || {};
		var runtimeData = runtimePreviewData(block);
		var name = escapeHtml(block.name || replaceEvery(block.type, "_", " "));
		var image;
		var items;
		var item;
		var ratio;
		var columns;
		var count;
		var title;
		var subtitle;
		var background;
		var textColor;

		switch (block.type) {
		case "app_header":
			return renderAppHeader(settings, name);

		case "hero_slider":
			items = Array.isArray(settings.items) ? settings.items.filter(function (slide) { return slide && slide.enabled !== ""; }) : [];
			item = items.length && settings.auto_play !== ""
				? items[Math.floor(Date.now() / numberInRange(settings.interval_ms, 4500, 1000, 20000)) % items.length]
				: (items[0] || {});
			image = safeImage(item.image_url);
			ratio = numberInRange(settings.aspect_ratio, 1.8, 0.45, 4);
			return '<div class="mobishop-preview-block mobishop-preview-hero is-' + escapeHtml(settings.overlay_position || "start") + (settings.indicator_position === "below" ? " has-indicators-below" : "") + '" style="aspect-ratio:' + ratio + ";margin-inline:" + numberInRange(settings.horizontal_padding, 16, 0, 32) + "px;border-radius:" + numberInRange(settings.border_radius, 24, 0, 48) + 'px">' + (image ? '<img src="' + image + '" alt="" style="object-fit:' + (settings.image_fit === "contain" ? "contain" : "cover") + '">' : '<div class="mobishop-preview-placeholder">' + name + "</div>") + ((item.title || item.subtitle || item.button_label) ? '<div class="mobishop-preview-hero__copy" style="background:rgba(17,24,39,' + numberInRange(settings.overlay_strength, 72, 0, 95) / 100 + ");color:" + safeColor(settings.text_color, "#FFFFFF") + '"><strong>' + escapeHtml(item.title || "") + "</strong><small>" + escapeHtml(item.subtitle || "") + "</small>" + (item.button_label ? "<b>" + escapeHtml(item.button_label) + "</b>" : "") + "</div>" : "") + (items.length > 1 && settings.show_indicators !== "" ? '<div class="mobishop-preview-dots is-' + escapeHtml(settings.indicator_style || "pill") + '">' + items.map(function (_, index) { return "<i" + (index === 0 ? ' class="is-active"' : "") + "></i>"; }).join("") + "</div>" : "") + "</div>";

		case "category_grid":
			columns = Math.round(numberInRange(settings.columns, 4, 2, 6));
			count = Math.round(numberInRange(settings.limit, 8, 1, 12));
			items = limitedItems(runtimeData.items, count, 12);
			if (settings.hide_empty !== "") {
				items = items.filter(function (category) {
					return !category || typeof category.count === "undefined" || Number(category.count) > 0;
				});
			}
			var categoryGap = numberInRange(settings.gap, 12, 0, 32);
			var categoryRowGap = numberInRange(settings.row_gap, categoryGap, 0, 80);
			return '<section class="mobishop-preview-section">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-category-grid is-' + escapeHtml(settings.layout || "grid") + ' is-align-' + escapeHtml(settings.items_alignment || "right") + (settings.layout === "carousel" ? " is-carousel" : "") + '" style="--mobishop-preview-columns:' + columns + ";--mobishop-preview-gap:" + categoryGap + "px;column-gap:" + categoryGap + "px;row-gap:" + categoryRowGap + 'px">' + (items.length ? items.map(function (category) { return renderCategoryCard(category, settings.show_names !== "", settings); }).join("") : sampleCards(count, "mobishop-preview-category-card", settings.show_names === "" ? "" : "Category")) + "</div></section>";

		case "image_banner":
			image = safeImage(settings.image_url);
			ratio = numberInRange(settings.aspect_ratio, 2.4, 0.45, 5);
			return '<div class="mobishop-preview-block mobishop-preview-banner" style="aspect-ratio:' + ratio + ";border-radius:" + numberInRange(settings.border_radius, 20, 0, 60) + 'px">' + (image ? '<img src="' + image + '" alt="' + escapeHtml(settings.semantic_label || "") + '" style="object-fit:' + (settings.image_fit === "contain" ? "contain" : "cover") + '">' : '<div class="mobishop-preview-placeholder">' + name + "</div>") + ((settings.title || settings.subtitle || settings.button_label) ? '<div class="mobishop-preview-banner__overlay" style="background:linear-gradient(0deg,rgba(0,0,0,' + numberInRange(settings.overlay_strength, 0, 0, 95) / 100 + '),transparent);color:' + safeColor(settings.text_color, "#FFFFFF") + '"><strong>' + escapeHtml(settings.title || "") + "</strong><small>" + escapeHtml(settings.subtitle || "") + "</small>" + (settings.button_label ? "<b>" + escapeHtml(settings.button_label) + "</b>" : "") + "</div>" : "") + "</div>";

		case "product_carousel":
			count = Math.round(numberInRange(settings.limit, 10, 1, 12));
			items = limitedItems(runtimeData.items, count, 12);
			return '<section class="mobishop-preview-section mobishop-preview-section--products">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-product-row" style="--mobishop-preview-product-width:' + numberInRange(settings.item_width, 168, 110, 260) * 0.7 + 'px">' + (items.length ? items.map(function (product) { return renderProductCard(product, settings); }).join("") : sampleCards(Math.min(count, 3), "mobishop-preview-product-card", "Product")) + "</div></section>";

		case "product_grid":
			columns = Math.round(numberInRange(settings.columns, 2, 1, 4));
			count = Math.round(numberInRange(settings.limit, 8, 1, 6));
			items = limitedItems(runtimeData.items, count, 6);
			return '<section class="mobishop-preview-section mobishop-preview-section--products">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-product-grid" style="--mobishop-preview-columns:' + columns + '">' + (items.length ? items.map(function (product) { return renderProductCard(product, settings); }).join("") : sampleCards(count, "mobishop-preview-product-card", "Product")) + "</div></section>";

		case "bundle_collection":
			count = Math.round(numberInRange(settings.limit, 6, 1, 12));
			items = limitedItems(runtimeData.items, count, 12);
			return '<section class="mobishop-preview-section mobishop-preview-section--bundles">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-bundle-row is-' + escapeHtml(settings.layout || "carousel") + '">' + (items.length ? items.map(function (bundle) {
				return '<article class="mobishop-preview-bundle-card" style="border-radius:' + numberInRange(settings.card_radius, 16, 0, 40) + 'px"><span class="dashicons dashicons-products"></span><strong>' + escapeHtml(bundle.name || "Bundle") + '</strong><small>' + escapeHtml(bundle.description || "") + '</small>' + (settings.show_discount === "" || !bundle.discount_value ? "" : '<b>' + escapeHtml(String(bundle.discount_value)) + '% off</b>') + '<em>' + escapeHtml(bundle.cta_label || "Customize bundle") + '</em></article>';
			}).join("") : sampleCards(Math.min(count, 3), "mobishop-preview-bundle-card", "Bundle")) + "</div></section>";

		case "section_header":
			return '<div class="mobishop-preview-section-heading mobishop-preview-section-heading--standalone"><div><strong>' + escapeHtml(settings.title || name) + "</strong>" + (settings.subtitle ? "<small>" + escapeHtml(settings.subtitle) + "</small>" : "") + "</div>" + (settings.show_view_all === "" ? "" : "<span>" + escapeHtml(settings.view_all_label || "View all") + " ‹</span>") + "</div>";

		case "brand_carousel":
			count = Math.round(numberInRange(settings.limit, 12, 1, 5));
			items = limitedItems(runtimeData.items, count, 5);
			return '<section class="mobishop-preview-section">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-brand-row' + (settings.layout === "grid" ? " is-grid" : "") + '" style="--mobishop-preview-columns:' + numberInRange(settings.columns, 4, 2, 6) + ";gap:" + numberInRange(settings.gap, 12, 0, 32) + 'px">' + (items.length ? items.map(function (brand) { return renderBrandCard(brand, runtimeData.item_width || settings.item_width, settings); }).join("") : sampleCards(count, "mobishop-preview-brand-card", "Brand")) + "</div></section>";

		case "quick_links":
			items = Array.isArray(settings.items) ? settings.items : [];
			columns = Math.round(numberInRange(settings.columns, 4, 2, 6));
			return '<section class="mobishop-preview-section">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-quick-links ' + (settings.layout === "grid" ? "is-grid" : "is-row") + '" style="--mobishop-preview-columns:' + columns + ";gap:" + numberInRange(settings.gap, 12, 0, 32) + 'px">' + (items.length ? items.map(function (link) { return renderQuickLink(link, settings); }).join("") : sampleCards(columns, "mobishop-preview-quick-link", "Link")) + "</div></section>";

		case "banner_grid":
			items = Array.isArray(settings.items) ? settings.items.filter(function (banner) { return banner && banner.enabled !== "" && banner.enabled !== "0" && banner.enabled !== 0 && banner.enabled !== false; }) : [];
			columns = Math.round(numberInRange(settings.columns, 2, 1, 3));
			return '<section class="mobishop-preview-section">' + blockHeading(settings, name, runtimeData) + '<div class="mobishop-preview-banner-grid is-' + escapeHtml(settings.layout || "equal") + '" style="--mobishop-preview-columns:' + columns + ";gap:" + numberInRange(settings.gap, 10, 0, 32) + 'px">' + (items.length ? items.map(function (banner) { return renderBannerTile(banner, settings); }).join("") : sampleCards(columns + 1, "mobishop-preview-banner-tile", "")) + "</div></section>";

		case "promo_strip":
			background = safeColor(settings.background_color, "#4f9f8f");
			textColor = safeColor(settings.text_color, "#ffffff");
			var promoMessages = settings.enable_transition !== "" && Array.isArray(settings.messages) ? settings.messages.filter(Boolean) : [];
			var promoIndex = promoMessages.length ? Math.floor(Date.now() / (numberInRange(settings.change_every, 4, 1, 60) * 1000)) % promoMessages.length : 0;
			var promoText = promoMessages[promoIndex] || settings.text || name;
			var promoWidth = settings.width === "" || typeof settings.width === "undefined" ? 100 : numberInRange(settings.width, 100, 10, 100);
			var promoHeight = settings.height === "" || typeof settings.height === "undefined" ? "auto" : numberInRange(settings.height, 40, 20, 240) + "px";
			return '<div class="mobishop-preview-promo is-' + escapeHtml(settings.transition_effect || "fade") + '" style="width:' + promoWidth + '%;min-height:' + promoHeight + ';background:' + background + ";color:" + textColor + '"><span>✦</span><strong>' + escapeHtml(promoText) + "</strong></div>";

		case "coupon_banner":
			image = safeImage(settings.image_url);
			return '<div class="mobishop-preview-coupon' + (image ? " has-image" : "") + '" style="background:' + safeColor(settings.background_color, "#DCEEE8") + ";color:" + safeColor(settings.text_color, "#1F2933") + ";border-radius:" + numberInRange(settings.border_radius, 20, 0, 48) + 'px">' + (image ? '<img src="' + image + '" alt="">' : "") + '<div class="mobishop-preview-coupon__overlay"><strong>' + escapeHtml(settings.title || name) + "</strong><small>" + escapeHtml(settings.description || "") + "</small>" + (settings.coupon_code ? '<code style="color:' + safeColor(settings.accent_color, "#2F806E") + '">▣ ' + escapeHtml(settings.coupon_code) + "</code>" : "") + "</div></div>";

		case "countdown":
			var remainingSeconds = Math.max(0, Math.floor((Date.parse(settings.ends_at || "") - Date.now()) / 1000));
			if (!isFinite(remainingSeconds)) { remainingSeconds = 0; }
			if (remainingSeconds === 0 && settings.ends_at) {
				return '<div class="mobishop-preview-countdown is-expired"><strong>' + escapeHtml(settings.expired_text || "Offer ended") + '</strong></div>';
			}
			var countdownDays = Math.floor(remainingSeconds / 86400);
			var visibleUnits = ["days", "days_hours", "days_hours_minutes", "days_hours_minutes_seconds"].indexOf(settings.visible_units) >= 0
				? settings.visible_units
				: settings.show_seconds !== ""
					? "days_hours_minutes_seconds"
					: settings.show_minutes !== ""
						? "days_hours_minutes"
						: settings.show_hours !== ""
							? "days_hours"
							: "days";
			var showCountdownDays = visibleUnits.indexOf("days") === 0;
			var showCountdownHours = visibleUnits.indexOf("hours") >= 0;
			var showCountdownMinutes = visibleUnits.indexOf("minutes") >= 0;
			var showCountdownSeconds = visibleUnits.indexOf("seconds") >= 0;
			var countdownHours = showCountdownDays
				? Math.floor((remainingSeconds % 86400) / 3600)
				: Math.floor(remainingSeconds / 3600);
			var countdownMinutes = Math.floor((remainingSeconds % 3600) / 60);
			var countdownSeconds = remainingSeconds % 60;
			var countdownUnits = [];
			if (showCountdownDays) { countdownUnits.push('<span>' + countdownDays + '<small>يوم</small></span>'); }
			if (showCountdownHours) { countdownUnits.push('<span>' + countdownHours + '<small>ساعة</small></span>'); }
			if (showCountdownMinutes) { countdownUnits.push('<span>' + countdownMinutes + '<small>دقيقة</small></span>'); }
			if (showCountdownSeconds) { countdownUnits.push('<span>' + countdownSeconds + '<small>ثانية</small></span>'); }
			return '<div class="mobishop-preview-countdown is-' + escapeHtml(settings.layout_style || "cards") + '" style="background:' + safeColor(settings.background_color, "#FFFFFF") + ";color:" + safeColor(settings.text_color, "#1F2933") + '"><strong>' + escapeHtml(settings.title || name) + '</strong><div style="--mobishop-countdown-box:' + safeColor(settings.box_color, "#E9EEEC") + '">' + countdownUnits.join('') + '</div></div>';

		case "video_banner":
			image = safeImage(settings.poster_url);
			ratio = numberInRange(settings.aspect_ratio, 1.8, 0.45, 4);
			var videoUrl = safeImage(settings.video_url);
			return '<div class="mobishop-preview-block mobishop-preview-video" style="aspect-ratio:' + ratio + '">' + (videoUrl ? '<video src="' + videoUrl + '" poster="' + image + '" ' + (settings.auto_play !== "" ? "autoplay " : "") + (settings.muted !== "" ? "muted " : "") + (settings.loop !== "" ? "loop " : "") + 'playsinline></video>' : (image ? '<img src="' + image + '" alt="">' : '<div class="mobishop-preview-placeholder">' + name + "</div>")) + (settings.auto_play !== "" ? "" : '<span class="mobishop-preview-video__play">▶</span>') + '</div>';

		case "text_block":
			background = safeColor(settings.background, "#ffffff");
			textColor = safeColor(settings.text_color, "#111111");
			return '<div class="mobishop-preview-text" style="background:' + background + ";color:" + textColor + ";text-align:" + (settings.alignment === "left" || settings.alignment === "center" ? settings.alignment : "right") + ";font-weight:" + (settings.font_weight === "bold" ? "700" : settings.font_weight === "medium" ? "500" : "400") + '"><strong style="font-size:' + numberInRange(settings.title_size, 22, 12, 48) + 'px">' + escapeHtml(settings.title || name) + '</strong><p style="font-size:' + numberInRange(settings.content_size, 15, 10, 32) + 'px">' + escapeHtml(settings.content || "") + "</p></div>";

		case "divider":
			return '<div class="mobishop-preview-divider" style="margin-block:' + numberInRange(settings.margin, 16, 0, 64) + "px;border-top:" + numberInRange(settings.thickness, 1, 1, 12) + "px solid " + safeColor(settings.color, "#e5e7eb") + '"></div>';

		case "spacer":
			return '<div class="mobishop-preview-spacer" style="height:' + numberInRange(settings.height, 24, 0, 160) + 'px"><span>' + numberInRange(settings.height, 24, 0, 160) + "px</span></div>";

		default:
			return '<div class="mobishop-preview-block"><div class="mobishop-preview-block__label">' + name + '</div><div class="mobishop-preview-placeholder">' + escapeHtml(replaceEvery(block.type, "_", " ")) + "</div></div>";
		}
	}

	function renderBlockFrame(block) {
		var settings = block.settings || {};
		var marginTop = numberInRange(settings.margin_top, 0, 0, 80);
		var marginBottom = numberInRange(settings.margin_bottom, 0, 0, 80);
		var marginHorizontal = numberInRange(settings.margin_horizontal, 0, 0, 40);
		var paddingVertical = numberInRange(settings.padding_vertical, 0, 0, 40);
		var spaceUp = numberInRange(settings.space_up, paddingVertical, 0, 80);
		var spaceDown = numberInRange(settings.space_down, paddingVertical, 0, 80);
		var paddingHorizontal = numberInRange(settings.padding_horizontal, 0, 0, 40);
		var radius = numberInRange(settings.block_radius, 0, 0, 50);
		var scale = numberInRange(settings.content_scale, 100, 80, 120) / 100;
		var background = String(settings.block_background || "").trim() === "" ? "transparent" : safeColor(settings.block_background, "transparent");

		return '<div class="mobishop-preview-focus-target mobishop-preview-block-frame" data-preview-block="' +
			escapeHtml(block.id) +
			'" style="margin:0 ' + marginHorizontal + 'px;transform:translateY(' + (marginBottom - marginTop) +
			'px);padding:' + spaceUp + 'px ' + paddingHorizontal + 'px ' + spaceDown + 'px;border-radius:' + radius +
			'px;background:' + background + ';--mobishop-preview-content-scale:' + scale + '">' +
			'<div class="mobishop-preview-block-frame__content">' + renderBlock(block) + '</div></div>';
	}

	var previewFrame = 0;
	var activePreviewBlock = "";
	function renderPreviewNow() {
		var blocks;
		var header;
		var footer;

		if (!previewContent) {
			return;
		}

		blocks = serializeBlocks().filter(function (block) {
			return Boolean(block.enabled);
		});
		// The Flutter bridge is loaded after this script. Preserve the latest
		// snapshot so its first message cannot miss the initial render event.
		window.mobishopHomePreviewBlocks = blocks;
		document.dispatchEvent(new CustomEvent("mobishop:home-preview-state", { detail: { blocks: blocks } }));

		header = renderFixedChrome("header");
		footer = renderFixedChrome("footer");
		previewContent.innerHTML = header + '<div class="mobishop-preview-home-body">' + (blocks.length ? blocks.map(renderBlockFrame).join("") : '<div class="mobishop-preview-empty">Add or enable an element to preview the Home Page.</div>') + '</div>' + footer;
		if(activePreviewBlock){var active=activePreviewBlock==="header"?previewContent.querySelector(".mobishop-app-header"):activePreviewBlock==="footer"?previewContent.querySelector(".mobishop-app-footer"):previewContent.querySelector('[data-preview-block="'+activePreviewBlock.replace(/"/g,"\\\"")+'"]');if(active){active.classList.add("is-editor-focused");}}
	}
	function renderPreview() {
		if (!window.requestAnimationFrame) { renderPreviewNow(); return; }
		if (previewFrame) { return; }
		previewFrame=window.requestAnimationFrame(function(){previewFrame=0;renderPreviewNow();});
	}

	function focusPreviewBlock(block) {
		if (!previewContent || !block) { return; }
		var id=(block.querySelector(".mobishop-block-id")||{}).value||block.dataset.libraryId||"";
		activePreviewBlock=block.dataset.chromePart||id;var target=block.dataset.chromePart?previewContent.querySelector(block.dataset.chromePart==="header"?".mobishop-app-header":".mobishop-app-footer"):previewContent.querySelector('[data-preview-block="'+id.replace(/"/g,"\\\"")+'"]');
		document.dispatchEvent(new CustomEvent("mobishop:home-preview-focus", {
			detail: { target: activePreviewBlock }
		}));
		toArray(previewContent.querySelectorAll(".is-editor-focused")).forEach(function(node){node.classList.remove("is-editor-focused");});
		if(target){target.classList.add("is-editor-focused");target.scrollIntoView({behavior:"smooth",block:"center"});}
	}

	function chromeField(card, suffix) {
		var fields = card ? card.querySelectorAll('[name$="[' + suffix + ']"]') : [];
		return fields.length ? fields[fields.length - 1] : null;
	}

	function chromeValue(card, suffix, fallback) {
		var input = chromeField(card, suffix);
		return input ? input.value : fallback;
	}

	function chromeChecked(card, suffix, fallback) {
		var input = chromeField(card, suffix);
		return input ? input.checked : fallback;
	}

	function renderFixedChrome(part) {
		var card = form.querySelector('[data-chrome-part="' + part + '"]');
		if (window.MobiShopChromePreview) { return part === "header" ? window.MobiShopChromePreview.renderHeader(card, "MobiShop", { collapseProgress: previewCollapseProgress, page: "home" }) : window.MobiShopChromePreview.renderFooter(card, { page: "home" }); }
		if (!card || !chromeChecked(card, "enabled", true)) { return ""; }
		if (part === "header") {
			var searchBar = chromeValue(card, "search_style", "icon") === "bar" && chromeChecked(card, "show_search", true);
			return '<header class="mobishop-app-header" style="height:' + Number(chromeValue(card, "height", 64)) + 'px;background:' + chromeValue(card, "background_color", "#FFFFFF") + ';color:' + chromeValue(card, "title_color", "#1F2933") + '"><span class="mobishop-app-header__leading"></span><div class="mobishop-app-header__title">' + (searchBar ? '<div class="mobishop-app-search" style="height:' + Number(chromeValue(card, "search_height", 40)) + 'px;border-radius:' + Number(chromeValue(card, "search_radius", 14)) + 'px;background:' + chromeValue(card, "search_background", "#F1F3F4") + '"><span>⌕ ' + escapeHtml(chromeValue(card, "search_placeholder", "Search products")) + '</span></div>' : '<strong>' + escapeHtml(chromeValue(card, "title", "MobiShop")) + '</strong>') + '</div><div class="mobishop-app-header__actions">' + (chromeChecked(card, "show_search", true) && !searchBar ? '<span class="mobishop-app-icon mobishop-app-icon--search"></span>' : '') + (chromeChecked(card, "show_cart", true) ? '<span class="mobishop-app-icon mobishop-app-icon--bag"></span>' : '') + '</div></header>';
		}
		return '<footer class="mobishop-app-footer" style="height:' + Number(chromeValue(card, "height", 72)) + 'px;background:' + chromeValue(card, "background_color", "#FFFFFF") + ';color:' + chromeValue(card, "inactive_color", "#6B7280") + '"><span class="is-active" style="color:' + chromeValue(card, "active_color", "#1F6F61") + '"><span class="mobishop-app-icon mobishop-app-icon--home"></span><b>Home</b></span><span><span class="mobishop-app-icon mobishop-app-icon--categories"></span><b>Categories</b></span><span><span class="mobishop-app-icon mobishop-app-icon--heart"></span><b>Wishlist</b></span><span><span class="mobishop-app-icon mobishop-app-icon--person"></span><b>Account</b></span></footer>';
	}

	function loadRuntimePreview() {
		// The exact Flutter bridge requests the same canonical payload and owns
		// the visible preview. Avoid running the expensive Home query twice.
		if (document.getElementById("mobishop-flutter-preview")) {
			return;
		}
		if (Array.isArray(config.previewBlocks)) {
			registerPreviewBlocks(config.previewBlocks);
		}

		if (!config.previewEndpoint || typeof window.fetch !== "function") {
			return;
		}

		window.fetch(String(config.previewEndpoint), {
			credentials: "same-origin",
			cache: "no-store"
		}).then(function (response) {
			if (!response.ok) {
				throw new Error("Home preview request failed with HTTP " + response.status + ".");
			}
			return response.json();
		}).then(function (payload) {
			if (!payload || !Array.isArray(payload.blocks)) {
				throw new Error("Home preview response did not contain blocks.");
			}
			registerPreviewBlocks(payload.blocks);
			renderPreview();
		}).catch(function (error) {
			if (window.console && window.console.warn) {
				window.console.warn("MobiShop Home preview kept its local fallback because runtime data could not be loaded.", error);
			}
		});
	}

	var livePreviewTimer = 0;
	function requestLiveRuntimePreview() {
		if (document.getElementById("mobishop-flutter-preview")) { return; }
		if (!config.livePreviewEndpoint || !config.restNonce || typeof window.fetch !== "function") { return; }
		window.clearTimeout(livePreviewTimer);
		livePreviewTimer = window.setTimeout(function () {
			window.fetch(String(config.livePreviewEndpoint), {
				method: "POST",
				credentials: "same-origin",
				cache: "no-store",
				headers: { "Content-Type": "application/json", "X-WP-Nonce": String(config.restNonce) },
				body: JSON.stringify({ blocks: serializeBlocks() })
			}).then(function (response) {
				if (!response.ok) { throw new Error("Live Home preview failed with HTTP " + response.status + "."); }
				return response.json();
			}).then(function (payload) {
				if (payload && Array.isArray(payload.blocks)) {
					registerPreviewBlocks(payload.blocks);
					renderPreview();
				}
			}).catch(function (error) {
				if (window.console && window.console.warn) { window.console.warn(error); }
			});
		}, 0);
	}

	function setCollapsed(block, collapsed) {
		var toggle;

		block.classList.toggle("is-collapsed", collapsed);
		toggle = block.querySelector(".mobishop-toggle-block-settings");
		if (toggle) {
			toggle.setAttribute("aria-expanded", collapsed ? "false" : "true");
		}
	}

	function openBlockEditor(block) {
		if (!block) {
			return;
		}
		getBlocks().forEach(function (candidate) {
			candidate.classList.toggle("is-editing", candidate === block);
			setCollapsed(candidate, candidate !== block);
		});
		builder.classList.add("is-editing");
		block.scrollIntoView({ block: "start", behavior: "smooth" });
	}

	function closeBlockEditor() {
		getBlocks().forEach(function (block) {
			block.classList.remove("is-editing");
			setCollapsed(block, true);
		});
		builder.classList.remove("is-editing");
	}

	function collapseAll(collapsed) {
		getBlocks().forEach(function (block) {
			setCollapsed(block, collapsed);
		});
	}

	function openPicker() {
		if (!picker) {
			return;
		}

		picker.hidden = false;
		picker.setAttribute("aria-hidden", "false");
		document.body.classList.add("mobishop-picker-open");
		window.setTimeout(function () {
			if (searchInput) {
				searchInput.focus();
			}
		}, 40);
	}

	function closePicker() {
		if (!picker) {
			return;
		}

		picker.hidden = true;
		picker.setAttribute("aria-hidden", "true");
		document.body.classList.remove("mobishop-picker-open");
	}

	function removeEmptyState() {
		var empty = document.getElementById("mobishop-builder-empty");
		if (empty) {
			empty.remove();
		}
	}

	function ensureEmptyState() {
		var empty;

		if (getBlocks().length || document.getElementById("mobishop-builder-empty")) {
			return;
		}

		empty = document.createElement("div");
		empty.id = "mobishop-builder-empty";
		empty.className = "mobishop-builder-empty";
		empty.innerHTML = '<span class="dashicons dashicons-screenoptions"></span><h2></h2><p></p><button type="button" class="button button-primary" data-mobishop-open-picker></button>';
		empty.querySelector("h2").textContent = labels.noElements || "No elements";
		empty.querySelector("p").textContent = labels.noElementsDescription || "Add an element to build the Home Page.";
		empty.querySelector("button").textContent = labels.addFirst || "Add First Element";
		builder.appendChild(empty);
	}

	function findBlockByReference(type, libraryId) {
		var blocks = getBlocks();
		var index;

		for (index = 0; index < blocks.length; index += 1) {
			if (blocks[index].dataset.type === type && blocks[index].dataset.libraryId === libraryId) {
				return blocks[index];
			}
		}

		return null;
	}

	function appendTemplate(templateId, type, libraryId, name, isNew) {
		var template = document.getElementById(templateId);
		var existing;
		var index;
		var blockId;
		var resolvedLibraryId;
		var html;
		var blocks;
		var block;
		var nameInput;
		var nameLabel;
		var createIntentInput;

		if (!template) {
			return null;
		}

		existing = findBlockByReference(type, libraryId);
		if (existing) {
			closePicker();
			existing.scrollIntoView({ behavior: "smooth", block: "center" });
			existing.classList.add("is-highlighted");
			window.setTimeout(function () {
				existing.classList.remove("is-highlighted");
			}, 1000);
			return existing;
		}

		index = getBlocks().length;
		blockId = generateId(type);
		resolvedLibraryId = libraryId || blockId;
		html = template.innerHTML;
		html = replaceEvery(html, "__INDEX__", String(index));
		html = replaceEvery(html, "987654321", String(index));
		html = replaceEvery(html, "__ORDER__", String(index + 1));
		html = replaceEvery(html, "__BLOCK_ID__", blockId);
		html = replaceEvery(html, "__LIBRARY_ID__", resolvedLibraryId);
		html = replaceEvery(html, "__BLOCK_NAME__", "");

		removeEmptyState();
		if (activeInsertionBlock && activeInsertionBlock.isConnected) {
			activeInsertionBlock.insertAdjacentHTML("afterend", html);
			block = activeInsertionBlock.nextElementSibling;
		} else {
			builder.insertAdjacentHTML("beforeend", html);
			blocks = getBlocks();
			block = blocks.length ? blocks[blocks.length - 1] : null;
		}

		if (block) {
			activeInsertionBlock = block;
			nameInput = block.querySelector(".mobishop-block-name-input");
			nameLabel = block.querySelector(".mobishop-block-name");
			createIntentInput = block.querySelector(".mobishop-block-create-intent");

			if (nameInput) {
				nameInput.value = name || "";
			}
			if (nameLabel) {
				nameLabel.textContent = name || labels.untitled || "Untitled Element";
			}
			if (createIntentInput) {
				createIntentInput.value = isNew ? "1" : "0";
			}

			block.dataset.isNew = isNew ? "true" : "false";
			block.draggable = false;
			setCollapsed(block, true);
			block.scrollIntoView({ behavior: "smooth", block: "center" });
		}

		updateIndexes();
		markDirty();
		renderPreview();
		closePicker();
		return block;
	}

	function setDraftStatus(block) {
		var statusInput = block.querySelector(".mobishop-block-status");
		var statusSelect = block.querySelector(".mobishop-block-status-select");
		var statusBadge = block.querySelector(".mobishop-builder-status");

		if (statusInput) {
			statusInput.value = "draft";
		}
		if (statusSelect) {
			statusSelect.value = "draft";
		}
		if (statusBadge) {
			statusBadge.classList.remove("mobishop-builder-status--published");
			statusBadge.classList.add("mobishop-builder-status--draft");
			statusBadge.textContent = labels.draft || "Draft";
		}
	}

	function duplicateBlock(block) {
		var clone = block.cloneNode(true);
		var typeField = clone.querySelector(".mobishop-block-type");
		var type = typeField ? typeField.value : "block";
		var newId = generateId(type);
		var idInput = clone.querySelector(".mobishop-block-id");
		var libraryInput = clone.querySelector(".mobishop-block-library-id");
		var sourceLibraryInput = clone.querySelector(".mobishop-block-source-library-id");
		var createIntentInput = clone.querySelector(".mobishop-block-create-intent");
		var editButton = clone.querySelector(".mobishop-edit-library-item");
		var nameInput = clone.querySelector(".mobishop-block-name-input");
		var nameLabel = clone.querySelector(".mobishop-block-name");

		if (idInput) {
			idInput.value = newId;
		}
		if (libraryInput) {
			if (sourceLibraryInput) {
				sourceLibraryInput.value = sourceLibraryInput.value || libraryInput.value;
			}
			libraryInput.value = newId;
		}
		if (editButton) {
			editButton.dataset.libraryId = newId;
		}
		if (createIntentInput) {
			createIntentInput.value = "1";
		}
		if (nameInput) {
			nameInput.value += labels.copySuffix || " Copy";
			if (nameLabel) {
				nameLabel.textContent = nameInput.value;
			}
		}

		clone.dataset.libraryId = newId;
		clone.dataset.isNew = "true";
		clone.draggable = false;
		setDraftStatus(clone);
		setCollapsed(clone, true);
		block.insertAdjacentElement("afterend", clone);
		activeInsertionBlock = clone;
		updateIndexes();
		markDirty();
		renderPreview();
		clone.scrollIntoView({ behavior: "smooth", block: "center" });
	}

	function reindexHeroItems(block) {
		var items = block.querySelectorAll(".mobishop-hero-block-item");
		toArray(items).forEach(function (item, itemIndex) {
			toArray(item.querySelectorAll('[name*="[settings][items]"]')).forEach(function (input) {
				input.name = input.name.replace(/(\[settings\]\[items\])\[[^\]]*\]/, "$1[" + itemIndex + "]");
			});
		});
	}

	function reindexRepeatableItems(block) {
		var items = block.querySelectorAll(".mobishop-repeatable-item");
		toArray(items).forEach(function (item, itemIndex) {
			toArray(item.querySelectorAll('[name*="[settings][items]"]')).forEach(function (input) {
				input.name = input.name.replace(/(\[settings\]\[items\])\[[^\]]*\]/, "$1[" + itemIndex + "]");
			});
		});
	}

	function addRepeatableItem(block) {
		var container = block.querySelector(".mobishop-repeatable-items");
		var template = block.querySelector(".tmpl-mobishop-repeatable-item");
		var itemIndex;
		var html;
		if (!container || !template) { return; }
		itemIndex = container.querySelectorAll(".mobishop-repeatable-item").length;
		html = replaceEvery(template.innerHTML, "__ITEM_INDEX__", String(itemIndex));
		container.insertAdjacentHTML("beforeend", html);
		reindexRepeatableItems(block);
		markDirty();
		renderPreview();
	}

	function addHeroSlide(block) {
		var container = block.querySelector(".mobishop-hero-block-items");
		var template = block.querySelector(".tmpl-mobishop-hero-block-item");
		var itemIndex;
		var html;

		if (!container || !template) {
			return;
		}

		itemIndex = container.querySelectorAll(".mobishop-hero-block-item").length;
		html = replaceEvery(template.innerHTML, "__ITEM_INDEX__", String(itemIndex));
		container.insertAdjacentHTML("beforeend", html);
		reindexHeroItems(block);
		markDirty();
		renderPreview();
	}

	function openMediaPicker(options, onSelect) {
		var frame;

		if (!window.wp || !window.wp.media) {
			return;
		}

		frame = window.wp.media(options);
		frame.on("select", onSelect.bind(null, frame));
		frame.open();
	}

	document.addEventListener("click", function (event) {
		var target = event.target;
		var createButton;
		var libraryButton;

		if (!target || target.nodeType !== 1) {
			return;
		}

		if (target.closest("[data-mobishop-open-picker]")) {
			openPicker();
			return;
		}
		if (target.closest("[data-mobishop-close-picker]")) {
			closePicker();
			return;
		}
		createButton = target.closest(".mobishop-create-element, .mobishop-element-group[data-block-type]");
		if (createButton) {
			var type = createButton.dataset.blockType || "";
			var label = createButton.dataset.blockLabel || "";
			if (type) {
				appendTemplate("tmpl-mobishop-block-" + type, type, generateId(type), label, true);
			}
			return;
		}

		libraryButton = target.closest(".mobishop-add-library-element");
		if (libraryButton) {
			appendTemplate(libraryButton.dataset.templateId || "", libraryButton.dataset.blockType || "", libraryButton.dataset.libraryId || "", libraryButton.dataset.blockName || "", false);
		}
	});

	builder.addEventListener("click", function (event) {
		var target = event.target;
		var block;
		var action;
		var name;
		var message;
		var item;

		if (!target || target.nodeType !== 1) {
			return;
		}

		block = target.closest(".mobishop-builder-block");
		if (!block) {
			return;
		}

		if (target.closest(".mobishop-add-promo-message")) {
			var messages = block.querySelector(".mobishop-promo-messages");
			var sample = block.querySelector('[name*="[settings]"]');
			var blockMatch = sample && sample.name.match(/^blocks\[([^\]]+)\]/);
			var nextIndex = messages ? Number(messages.dataset.nextIndex || messages.children.length) : 0;
			if (messages && blockMatch) {
				var row = document.createElement("div");
				row.className = "mobishop-promo-message-row";
				var input = document.createElement("input");
				input.type = "text";
				input.name = "blocks[" + blockMatch[1] + "][settings][messages][" + nextIndex + "]";
				var remove = document.createElement("button");
				remove.type = "button";
				remove.className = "button mobishop-remove-promo-message";
				remove.textContent = "Remove";
				row.appendChild(input); row.appendChild(remove); messages.appendChild(row);
				messages.dataset.nextIndex = String(nextIndex + 1);
				input.focus(); markDirty(); renderPreview(); requestLiveRuntimePreview();
			}
			return;
		}
		if (target.closest(".mobishop-remove-promo-message")) {
			var promoRow = target.closest(".mobishop-promo-message-row");
			if (promoRow) { promoRow.remove(); markDirty(); renderPreview(); requestLiveRuntimePreview(); }
			return;
		}

		if (target.closest(".mobishop-toggle-block-settings")) {
			if (block.classList.contains("is-editing")) {
				closeBlockEditor();
			} else {
				openBlockEditor(block);
			}
			return;
		}

		if (target.closest(".mobishop-delete-block")) {
			name = block.querySelector(".mobishop-block-name");
			name = name ? name.textContent.trim() : labels.untitled || "Untitled Element";
			message = labels.deleteConfirm || "Remove this element from the Home page?";
			if (!window.confirm(message + "\n" + name)) {
				return;
			}
			block.remove();
			if (builder.classList.contains("is-editing")) {
				closeBlockEditor();
			}
			updateIndexes();
			ensureEmptyState();
			markDirty();
			renderPreview();
			return;
		}

		if (target.closest(".mobishop-duplicate-block")) {
			duplicateBlock(block);
			return;
		}

		if (target.closest(".mobishop-add-hero-block-item")) {
			addHeroSlide(block);
			return;
		}

		if (target.closest(".mobishop-add-repeatable-item")) {
			addRepeatableItem(block);
			return;
		}

		if (target.closest(".mobishop-remove-repeatable-item")) {
			item = target.closest(".mobishop-repeatable-item");
			if (item) {
				item.remove();
				reindexRepeatableItems(block);
				markDirty();
				renderPreview();
			}
			return;
		}

		if (target.closest(".mobishop-remove-hero-block-item")) {
			item = target.closest(".mobishop-hero-block-item");
			if (item) {
				item.remove();
				reindexHeroItems(block);
				markDirty();
				renderPreview();
			}
			return;
		}

		if (target.closest(".mobishop-select-hero-block-image, .mobishop-hero-block-image-preview")) {
			item = target.closest(".mobishop-hero-block-item");
			openMediaPicker({ title: "Choose slide image", button: { text: "Use image" }, multiple: false }, function (frame) {
				var selection = frame.state().get("selection").first();
				var attachment = selection ? selection.toJSON() : null;
				var input = item ? item.querySelector(".mobishop-hero-block-image-url") : null;
				var preview = item ? item.querySelector(".mobishop-hero-block-image-preview") : null;
				if (!attachment || !attachment.url) {
					return;
				}
				if (input) {
					input.value = attachment.url;
				}
				if (preview) {
					preview.src = attachment.url;
					preview.hidden = false;
					preview.style.display = "";
				}
				markDirty();
				renderPreview();
			});
			return;
		}

		action = target.closest(".mobishop-select-banner-image, .mobishop-select-media, .mobishop-select-app-header-logo, .mobishop-banner-image-preview, .mobishop-media-preview");
		if (action) {
			openMediaPicker({ title: "Choose image", button: { text: "Use image" }, multiple: false }, function (frame) {
				var selection = frame.state().get("selection").first();
				var attachment = selection ? selection.toJSON() : null;
				var field = action.closest(".mobishop-builder-field");
				var repeatableItem = action.closest(".mobishop-banner-editor-item");
				var input = field ? field.querySelector(".mobishop-banner-image-url, .mobishop-media-url, .mobishop-app-header-logo-url") : null;
				var preview = field ? field.querySelector(".mobishop-banner-image-preview, .mobishop-media-preview") : null;
				input = input || (repeatableItem ? repeatableItem.querySelector(".mobishop-media-url") : null);
				preview = preview || (repeatableItem ? repeatableItem.querySelector(".mobishop-media-preview") : null);
				if (!attachment || !attachment.url) {
					return;
				}
				if (input) {
					input.value = attachment.url;
				}
				if (preview) {
					preview.src = attachment.url;
					preview.hidden = false;
					preview.style.display = "";
				}
				markDirty();
				renderPreview();
			});
		}
	});

	function applyElementPickerFilters() {
		var activeFilter = picker ? picker.querySelector(".mobishop-element-category-filter [data-mobishop-element-category].is-active") : null;
		var selectedCategory = activeFilter ? activeFilter.dataset.mobishopElementCategory || "all" : "all";
		var searchValue = searchInput ? searchInput.value.trim().toLocaleLowerCase() : "";
		var visibleGroups = 0;
		var noResults;

		toArray(picker ? picker.querySelectorAll(".mobishop-element-group") : []).forEach(function (group) {
			var matchesCategory = selectedCategory === "all" || group.dataset.elementCategory === selectedCategory;
			var matchesSearch = group.textContent.toLocaleLowerCase().indexOf(searchValue) !== -1;
			var visible = matchesCategory && matchesSearch;
			group.hidden = !visible;
			visibleGroups += visible ? 1 : 0;
		});

		noResults = document.getElementById("mobishop-element-picker-no-results");
		if (noResults) {
			noResults.hidden = visibleGroups !== 0;
		}
	}

	if (picker) {
		picker.addEventListener("click", function (event) {
			var filterButton = event.target.closest(".mobishop-element-category-filter [data-mobishop-element-category]");
			if (!filterButton || !picker.contains(filterButton)) {
				return;
			}
			toArray(picker.querySelectorAll(".mobishop-element-category-filter [data-mobishop-element-category]")).forEach(function (button) {
				var active = button === filterButton;
				button.classList.toggle("is-active", active);
				button.setAttribute("aria-pressed", active ? "true" : "false");
			});
			applyElementPickerFilters();
		});
	}

	builder.addEventListener("change", function (event) {
		var target = event.target;
		var block;
		var hidden;
		var badge;

		if (!target || target.nodeType !== 1) {
			return;
		}

		if (target.classList.contains("mobishop-block-status-select")) {
			block = target.closest(".mobishop-builder-block");
			hidden = block ? block.querySelector(".mobishop-block-status") : null;
			badge = block ? block.querySelector(".mobishop-builder-status") : null;
			if (hidden) {
				hidden.value = target.value;
			}
			if (badge) {
				badge.textContent = target.value === "published" ? labels.published || "Published" : labels.draft || "Draft";
				badge.className = "mobishop-builder-status mobishop-builder-status--" + target.value;
			}
		}

		if (/\[action_type\]$/.test(String(target.name || ""))) {
			makeActionValueControl(target, event.isTrusted === true);
		}
		if (target.classList.contains("mobishop-promo-transition-toggle")) {
			var promoBlock = target.closest(".mobishop-builder-block");
			var transitionFields = promoBlock && promoBlock.querySelector(".mobishop-promo-transition-fields");
			if (transitionFields) { transitionFields.hidden = !target.checked; }
		}
		if (target.classList.contains("mobishop-countdown-layout")) {
			var layoutPreview = target.closest(".mobishop-builder-field").querySelector(".mobishop-countdown-layout-preview");
			if (layoutPreview) { layoutPreview.className = "mobishop-countdown-layout-preview is-" + target.value; }
		}
		if (target.classList.contains("mobishop-countdown-visible-units")) {
			var countdownBlock = target.closest(".mobishop-builder-block");
			var countdownUnitPreview = countdownBlock && countdownBlock.querySelector(".mobishop-countdown-layout-preview");
			var selectedUnits = {
				days: ["days"],
				days_hours: ["days", "hours"],
				days_hours_minutes: ["days", "hours", "minutes"],
				days_hours_minutes_seconds: ["days", "hours", "minutes", "seconds"]
			}[target.value] || ["days", "hours", "minutes", "seconds"];
			if (countdownUnitPreview) {
				toArray(countdownUnitPreview.querySelectorAll("[data-countdown-unit]")).forEach(function (unit) {
					unit.hidden = selectedUnits.indexOf(unit.dataset.countdownUnit) < 0;
				});
			}
		}

		markDirty();
		renderPreview();
		requestLiveRuntimePreview();
	});

	builder.addEventListener("input", function (event) {
		var target = event.target;
		var block;
		var name;

		if (!target || target.nodeType !== 1) {
			return;
		}

		if (target.classList.contains("mobishop-block-name-input")) {
			block = target.closest(".mobishop-builder-block");
			name = block ? block.querySelector(".mobishop-block-name") : null;
			if (name) {
				name.textContent = target.value.trim() || labels.untitled || "Untitled Element";
			}
		}
		if (target.classList.contains("mobishop-block-background-picker")) {
			var backgroundValue = target.parentNode.querySelector(".mobishop-block-background-value");
			if (backgroundValue) { backgroundValue.value = target.value; }
		}
		if (target.classList.contains("mobishop-block-background-value") && /^#[0-9a-f]{6}$/i.test(target.value.trim())) {
			var backgroundPicker = target.parentNode.querySelector(".mobishop-block-background-picker");
			if (backgroundPicker) { backgroundPicker.value = target.value.trim(); }
		}

		markDirty();
		renderPreview();
		requestLiveRuntimePreview();
	});

	form.addEventListener("input", function (event) {
		if (event.target && event.target.closest && event.target.closest(".mobishop-fixed-chrome-card")) { markDirty(); renderPreview(); }
	});
	form.addEventListener("change", function (event) {
		if (event.target && event.target.closest && event.target.closest(".mobishop-fixed-chrome-card")) { markDirty(); renderPreview(); }
	});
	form.addEventListener("click", function(event){
		var block=event.target.closest(".mobishop-builder-block,.mobishop-fixed-chrome-card");
		if(block && event.target.closest(".mobishop-builder-block__header,.mobishop-page-card__header")){
			focusPreviewBlock(block);
			if (block.classList.contains("mobishop-builder-block")) {
				toArray(builder.querySelectorAll(".is-insertion-target")).forEach(function (item) { item.classList.remove("is-insertion-target"); });
				activeInsertionBlock = block;
				block.classList.add("is-insertion-target");
			}
		}
	});

	builder.addEventListener("pointerdown", function (event) {
		var target = event.target;
		var handle;
		var block;

		if (!target || target.nodeType !== 1) {
			return;
		}

		handle = target.closest(".mobishop-builder-drag");
		block = handle ? handle.closest(".mobishop-builder-block") : null;
		if (block) {
			block.draggable = true;
		}
	});

	builder.addEventListener("dragstart", function (event) {
		var target = event.target;
		var block;

		if (!target || target.nodeType !== 1) {
			return;
		}

		block = target.closest(".mobishop-builder-block");
		if (!block || !block.draggable) {
			event.preventDefault();
			return;
		}

		draggedBlock = block;
		block.classList.add("is-dragging");

		dragPreview = document.createElement("span");
		dragPreview.classList.add("mobishop-builder-drag-preview");
		document.body.appendChild(dragPreview);
		if (event.dataTransfer) {
			event.dataTransfer.effectAllowed = "move";
			event.dataTransfer.setData("text/plain", block.dataset.libraryId || "");
			if (typeof event.dataTransfer.setDragImage === "function") {
				event.dataTransfer.setDragImage(dragPreview, 0, 0);
			}
		}
	});

	builder.addEventListener("dragover", function (event) {
		var target = event.target;
		var targetBlock;
		var rect;
		var after;
		var previousRects;

		if (!draggedBlock) {
			return;
		}

		event.preventDefault();
		if (!target || target.nodeType !== 1) {
			return;
		}

		targetBlock = target.closest(".mobishop-builder-block");
		if (!targetBlock || targetBlock === draggedBlock) {
			return;
		}

		rect = targetBlock.getBoundingClientRect();
		after = event.clientY > rect.top + rect.height / 2;
		if (
			(after && draggedBlock.previousElementSibling === targetBlock) ||
			(!after && draggedBlock.nextElementSibling === targetBlock)
		) {
			return;
		}

		previousRects = new Map();
		toArray(builder.querySelectorAll(".mobishop-builder-block:not(.is-dragging)")).forEach(function (item) {
			previousRects.set(item, item.getBoundingClientRect());
		});

		targetBlock.insertAdjacentElement(after ? "afterend" : "beforebegin", draggedBlock);
		previousRects.forEach(function (previousRect, item) {
			var nextRect = item.getBoundingClientRect();
			var distance = previousRect.top - nextRect.top;

			if (Math.abs(distance) < 1) {
				return;
			}

			item.style.transition = "none";
			item.style.transform = "translateY(" + distance + "px)";
			window.requestAnimationFrame(function () {
				item.style.transition = "";
				item.style.transform = "";
			});
		});
	});

	builder.addEventListener("dragend", function () {
		if (draggedBlock) {
			draggedBlock.classList.remove("is-dragging");
			draggedBlock.draggable = false;
		}
		if (dragPreview) {
			dragPreview.remove();
		}
		draggedBlock = null;
		dragPreview = null;
		updateIndexes();
		markDirty();
		renderPreview();
	});

	if (searchInput) {
		searchInput.addEventListener("input", applyElementPickerFilters);
	}

	builder.addEventListener("pointerdown", function (event) {
		var target = event.target;
		var active = document.activeElement;
		var interactive = target && target.closest && target.closest("input, select, textarea, button, a, label, [contenteditable='true'], .mobishop-builder-drag");
		if (!interactive && active && builder.contains(active) && /^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test(active.tagName) && typeof active.blur === "function") {
			active.blur();
		}
	});

	document.addEventListener("keydown", function (event) {
		if (event.key === "Escape") {
			closePicker();
			closeBlockEditor();
		}
	});

	form.addEventListener("submit", function () {
		updateIndexes();
		if (blocksPayload) {
			blocksPayload.value = encodePayload(JSON.stringify(serializeBlocks()));
		}
	});

	if (phoneScreen) {
		phoneScreen.addEventListener("scroll", function () {
			previewCollapseProgress = Math.max(0, Math.min(1, phoneScreen.scrollTop / 64));
			if (window.MobiShopChromePreview) {
				window.MobiShopChromePreview.updateHeaderProgress(previewContent.querySelector(".mobishop-app-header"), previewCollapseProgress);
			}
		}, { passive: true });
	}

	getBlocks().forEach(function (block) {
		block.draggable = false;
		setCollapsed(block, true);
	});
	refreshActionValueControls(builder); refreshQuickLinkNavigation(builder);
	if (window.MutationObserver) {
		new MutationObserver(function (mutations) {
			mutations.forEach(function (mutation) {
				toArray(mutation.addedNodes).forEach(function (node) {
					if (node && node.nodeType === 1) {
						if (/\[action_type\]$/.test(String(node.name || ""))) {
							makeActionValueControl(node);
						}
						refreshActionValueControls(node); refreshQuickLinkNavigation(node);
					}
				});
			});
		}).observe(builder, { childList: true, subtree: true });
	}
	updateIndexes();
	loadRuntimePreview();
	renderPreview();
}());

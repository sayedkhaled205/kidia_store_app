window.addEventListener('load', async () => {
    const width = Number(new URLSearchParams(location.search).get('width'));
    if (width) document.body.style.width = width + 'px';
    if (location.search.includes('preview')) return;
    const result = document.querySelector('#result');
    let n = 0;
    function check(condition, message) {
        if (!condition) throw new Error(message);
        n++;
    }
    const find = selector => document.querySelector(selector);
    const fields = selector => Array.from(document.querySelectorAll(selector));
    const click = name => find('[data-kg="' + name + '"]').click();
    const menu = find('[data-kg="template"]');
    const header = () => fields('thead select').map(field => field.value);
    const sizes = () => fields('tbody th input').map(field => field.value);
    const form = find('form');
    const hidden = find('[name="_kidia_chart_edit"]');
    const payload = () => JSON.parse(hidden.value);
    const value = (field, text) => {
        field.value = text;
        field.dispatchEvent(new Event(field.tagName === 'SELECT' ? 'change' : 'input', { bubbles: true }));
    };
    const choose = preset => value(menu, preset);
    const save = find('[data-kg="save"]');
    window.ajaxurl = '/mock-editor';
    const pending = [];
    window.fetch = (url, options) => new Promise(resolve => {
        pending.push({ url, options, resolve });
    });
    async function reply(data, success = true) {
        const request = pending.shift();
        request.resolve({ ok:success, json:async () => ({ success, data }) });
        await Promise.resolve(); await Promise.resolve(); await Promise.resolve();
    }
    try {
        check(find('.kg-editor').hidden === false, 'editor rendered');
        check(hidden.value === '', 'no initial edits');
        check(save.disabled && save.type === 'button', 'save disabled before changes');
        check(sizes().join() === '4Y,5Y,6Y', 'saved sizes plus prefills');
        check(find('tbody td input').value === '27', 'saved value');
        check(!find('tbody tr:last-child td input').value, 'no fake measurements');
        check(!find('[data-kg="sync"]') && save.closest('.kg-tools') && !find('thead input'), 'only save above dropdowns');
        check(fields('thead select option').some(o => o.value === 'طول القدم'), 'site history');
        click('dimensions');
        check(!find('.kg-dimensions').hidden && find('.kg-editor').hidden, 'switch to catalogue');
        value(find('[data-kg="name"]'), 'عرض الصدر');
        click('register');
        check(!pending.length && find('.kg-feedback.kg-error'), 'duplicate standard');
        value(find('[data-kg="name"]'), 'محيط الذراع');
        click('register');
        check(pending[0].options.body.get('action')==='kidia_guide_dimension', 'new registration');
        await reply({ custom:['طول القدم','محيط الذراع'], revision:'new-list' });
        click('measurements');
        check(!hidden.value && fields('thead select option').some(o => o.value === 'محيط الذراع'), 'registry updates choices without dirtying chart');
        choose('tshirt');
        check(header().join() === 'عرض الكتف,عرض الصدر,طول الكم,الطول الكلي', 't-shirt');
        choose('romper');
        check(payload().rows[0].values.join() === '32,27,,', 'romper keeps existing data by name');
        window.confirm = () => false;
        choose('pants');
        check(menu.value === 'romper' && payload().preset === 'romper', 'cancelled destructive template change');
        window.confirm = () => true;
        choose('pants');
        check(header().join() === 'محيط الوسط,طول الحجر,الطول الكلي', 'trousers');
        check(find('.kg-error'), 'no removing old chart by blank edit');
        choose('outfit');
        check(header().length === 6, 'set');
        const scroll = find('.kg-scroll');
        check(document.body.scrollWidth <= document.body.clientWidth && scroll.scrollWidth > scroll.clientWidth, 'responsive overflow');
        const x = find('thead th').getBoundingClientRect().right;
        scroll.scrollLeft = -300;
        check(Math.abs(find('thead th').getBoundingClientRect().right - x) < 1, 'size column pinned');
        const cell = find('tbody td input');
        for (const text of ['-2', '0', '99999', '1.234', '21-12', '1-', 'hello']) {
            value(cell, text);
            check(cell.getAttribute('aria-invalid') === 'true' && form.checkValidity(), 'invalid without blocking publish ' + text);
            check(save.disabled, 'invalid chart direct save blocked');
        }
        for (const text of ['32.5', '٣١٫٥', '35—39', '٣٥–٣٧', '2,25', '9999.99']) {
            value(cell, text);
            check(cell.getAttribute('aria-invalid') === 'false' && !find('.kg-error'), 'valid value ' + text);
        }
        find('#product_attributes option:last-child').selected = true;
        find('#product_attributes select').dispatchEvent(new Event('change',{bubbles:true}));
        check(sizes().join() === '4Y,5Y,6Y,7Y', 'dynamic variation selection and ignores colors');
        check(payload().rows[0].values[0]==='9999.99' && payload().rows.length===4, 'automatic merge preserves unsaved edits');
        click('add-row');
        value(find('tbody tr:last-child th input'), '4y');
        check(find('.kg-error'), 'duplicate sizes');
        value(find('tbody tr:last-child th input'), '8Y');
        check(payload().rows.at(-1).size === '8Y', 'manual row edit');
        click('add-column');
        check(find('.kg-error') && document.activeElement === find('thead th:last-child select'), 'blank column invalid and focused');
        value(find('thead th:last-child select'), 'طول القدم');
        check(find('tbody tr:last-child td:last-child input').getAttribute('aria-label') === '8Y، طول القدم، سم', 'new cells follow selected label');
        value(find('tbody tr:last-child td:last-child input'), '15');
        check(payload().columns.at(-1) === 'طول القدم' && payload().rows.at(-1).values.at(-1) === '15', 'custom column edit');
        find('thead th:last-child button').click();
        check(payload().columns.length === 6 && payload().rows.at(-1).values.length === 6, 'column removal');
        find('tbody tr:last-child button').click();
        check(payload().rows.length === 4, 'row removal');
        click('clear');
        check(payload().action === 'clear' && header().length === 2 && sizes().length === 4, 'explicit clear');
        value(find('tbody td input'), '25');
        check(payload().action === 'edit', 'replacing chart after clear');
        check([...new FormData(form).keys()].join() === '_kidia_chart_nonce,_kidia_chart_edit', 'single JSON payload + nonce');
        find('#product_attributes select').dispatchEvent(new Event('change',{bubbles:true}));
        check(!save.disabled && find('.kg-status').textContent.includes('حفظ جدول المقاسات'), 'sync guides to save');
        click('save');
        click('save');
        check(save.disabled && pending.length === 1 && pending[0].url === '/mock-editor', 'only one save at a time');
        const params = pending[0].options.body;
        check(params.get('product_id') === '77' && params.get('action') === 'kidia_guide_save_chart'
            && params.get('_kidia_chart_nonce') === 'kidia_chart_77' && params.get('_kidia_chart_edit') === hidden.value,
            'save sends product, nonce, payload');
        await reply({ snapshot:'one', nonce:'new', rowCount:1 });
        check(!hidden.value && save.disabled && find('.kg-status').textContent.includes('تم حفظ جدول المقاسات'), 'AJAX success');
        value(find('tbody td input'), '26');
        check(payload().snapshot === 'one', 'new edits use refreshed snapshot');
        click('save');
        check(pending[0].options.body.get('_kidia_chart_nonce') === 'new', 'second save uses refreshed nonce');
        value(find('tbody td input'), '29');
        await reply({ snapshot:'two', nonce:'fresh', rowCount:1 });
        check(payload().snapshot === 'two' && payload().rows[0].values[0] === '29' && !save.disabled, 'new edits preserved after stale response');
        click('save');
        await reply({ message:'رفض' }, false);
        check(hidden.value && !save.disabled && find('.kg-error')?.textContent === 'رفض', 'request failure preserves edits');
        click('save');
        await reply({ snapshot:'three', nonce:'fresh', rowCount:1 });
        check(!hidden.value && save.disabled && !find('.kg-error'), 'retry succeeds');
        click('clear');
        click('save');
        check(JSON.parse(pending[0].options.body.get('_kidia_chart_edit')).action === 'clear', 'confirmed clear only');
        await reply({ snapshot:'four', nonce:'fresh', rowCount:0 });
        check(!hidden.value && save.disabled && find('.kg-status').textContent.includes('تم مسح'), 'clear persisted');
        result.textContent = 'PASS ' + n + ' editor checks at ' + document.body.clientWidth + 'px';
    } catch (e) {
        result.textContent = 'FAIL after ' + n + ': ' + e.message;
    }
});

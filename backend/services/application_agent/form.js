// Describe controls without sending their current contents to the model.
(elements) => {
  const clean = text => (text || '').replace(/\s+/g, ' ').trim().slice(0, 300);
  const seen = new Set();
  const result = [];
  elements.forEach((el, index) => {
    const kind = el.type || el.tagName.toLowerCase();
    if (el.disabled || el.readOnly || ['hidden','reset','button','submit','image','search'].includes(kind)) return;
    if (kind !== 'file' && (!el.getClientRects().length || getComputedStyle(el).visibility === 'hidden')) return;
    const labelledBy = (el.getAttribute('aria-labelledby') || '').split(' ')
      .map(id => document.getElementById(id)?.innerText).join(' ').trim();
    const labelOf = node => clean(node.getAttribute('aria-label') || node.labels?.[0]?.innerText
        || node.placeholder || node.name || node.id);
    const legend = clean(el.closest('fieldset')?.querySelector('legend')?.innerText);
    let label = labelledBy || labelOf(el);
    let options = [];
    let members = [];
    if (kind === 'radio') {
      if (seen.has(el.name)) return;
      seen.add(el.name);
      elements.forEach((other, i) => {
        if (other.type === 'radio' && other.name === el.name && !other.disabled) {
          members.push(i);
          options.push(labelOf(other) || other.value);
        }
      });
      label = legend || el.name || label;
    } else if (el.options) {
      options = [...el.options].filter(o => !o.disabled && o.value).map(o => o.label);
    } else if (kind === 'checkbox') {
      options = ['Yes', 'No'];
      label = clean(legend + ' ' + label);
    }
    if (/^(search|search jobs|newsletter|subscribe)$/i.test(label)) return;
    if (el.autocomplete === 'one-time-code') label = 'One-time code';
    result.push({index, label: label || 'Unlabelled field', kind, options, members,
      required: el.required || el.getAttribute('aria-required') === 'true',
      invalid: el.getAttribute('aria-invalid') === 'true' || !el.validity.valid,
      name: el.name || el.id || '', populated: kind === 'checkbox' || kind === 'radio'
        ? el.checked : Boolean(el.value)});
  });
  return result;
}

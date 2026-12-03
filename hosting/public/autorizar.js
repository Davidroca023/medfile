// Muestra el código que venía en el QR (…/autorizar?code=XXXX-XXXX). Solo texto, nunca HTML.
'use strict';
const code = new URLSearchParams(location.search).get('code') || '';
document.getElementById('code').textContent = /^[A-Z]{4}-[A-Z]{4}$/.test(code) ? code : '';

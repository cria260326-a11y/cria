import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App.jsx';
import UnderConstruction from './UnderConstruction.jsx';
import './index.css';

// Per ora la radice del sito mostra «Under construction»; il sito di prova
// sta sotto /test. Gli indirizzi vecchi (senza /test) vengono portati lì.
const percorso = window.location.pathname;
const inTest = percorso === '/test' || percorso.startsWith('/test/');
const radice = percorso === '/' || percorso === '/index.html';

if (!inTest && !radice) {
	window.location.replace('/test' + percorso + window.location.search + window.location.hash);
} else {
	ReactDOM.createRoot(document.getElementById('root')).render(
		<React.StrictMode>
			{radice ? <UnderConstruction /> : <App />}
		</React.StrictMode>
	);
}

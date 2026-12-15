/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  darkMode: 'class',
  theme: {
    extend: {
      colors: { primary: '#4F46E5', accent: '#F5B83D' },
      fontFamily: { sans: ['Inter', 'ui-sans-serif', 'system-ui'] },
      boxShadow: { soft: '0 12px 40px rgba(15, 23, 42, 0.08)' },
    },
  },
  plugins: [],
};

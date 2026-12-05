module.exports = {
  root: true,
  extends: '@react-native',
  ignorePatterns: ['build/', 'prototypes/'],
  overrides: [
    {
      files: ['src/**/*.ts', 'src/**/*.tsx'],
      excludedFiles: [
        '**/*.test.ts',
        '**/*.test.tsx',
        'src/ui/designTokens.ts',
        'src/diagnostics/**',
        'src/player/**',
      ],
      rules: {
        'no-restricted-syntax': [
          'error',
          {
            selector: 'Property[key.name="borderRadius"][value.type="Literal"][value.value!=0]',
            message: 'Use orvexRadius.* from src/ui/designTokens.ts instead of a numeric borderRadius literal.',
          },
          {
            selector: 'Property[key.name="fontSize"][value.type="Literal"]',
            message: 'Use ...orvexType.* from src/ui/designTokens.ts instead of a numeric fontSize literal.',
          },
        ],
      },
    },
  ],
};

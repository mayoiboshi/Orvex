/**
 * @format
 */

import { AppRegistry } from 'react-native';
import App from './App';
import { name as appName } from './app.json';

AppRegistry.registerComponent(appName, () => App);

// Isolated simulator launch-argument probe; never selected on physical devices.
AppRegistry.registerComponent('OrvexExpoP0', () => require('./src/diagnostics/ExpoP0Probe').default);

AppRegistry.registerComponent('OrvexHomeP2', () => require('./src/diagnostics/HomeP2Probe').default);

AppRegistry.registerComponent('OrvexHomeP3Visibility', () => require('./src/diagnostics/HomeP2Probe').VisibilityProbe);

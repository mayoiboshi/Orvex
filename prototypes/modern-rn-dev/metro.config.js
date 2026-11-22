// Offline dev target only: read existing frozen dependency installation.
const path=require('path');
const modules=process.env.ORVEX_EXISTING_NODE_MODULES;
if(!modules)throw new Error('ORVEX_EXISTING_NODE_MODULES must name the reviewed existing installation');
const {getDefaultConfig,mergeConfig}=require(path.join(modules,'@react-native/metro-config/dist/index.js'));
const root=path.resolve(__dirname,'../..');
module.exports=mergeConfig(getDefaultConfig(root),{watchFolders:[modules],resolver:{nodeModulesPaths:[modules],useWatchman:false},maxWorkers:2});

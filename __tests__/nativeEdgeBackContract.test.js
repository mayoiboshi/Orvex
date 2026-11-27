/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource} = require('../scripts/readNativeSource');
const source = readNativeComponentsSource();
const edge = source.slice(source.indexOf('@interface RCTOrvexEdgeBackView'));
const spec = fs.readFileSync(path.join(__dirname, '../specs/OrvexEdgeBackViewNativeComponent.ts'), 'utf8');
const mapping = require('../package.json').codegenConfig.ios.componentProvider;
// Source contracts only: touch reachability and scroll arbitration require device QA.
test('separate Fabric component uses native left-edge recognizer without a nav stack', () => {
  expect(mapping.OrvexEdgeBackView).toBe('RCTOrvexEdgeBackView');
  expect(spec).toContain('routeToken?: string');
  expect(spec).toContain('gestureId: CodegenTypes.Int32');
  expect(edge).toContain('UIScreenEdgePanGestureRecognizer');
  expect(edge).toContain('_edgeBackPan.edges=UIRectEdgeLeft');
  expect(edge).toContain('[self addGestureRecognizer:_edgeBackPan]');
  expect(edge).not.toMatch(/interactivePopGestureRecognizer|UINavigationController \*/);
});
test('phone portrait detail scope rejects modals, hidden state and bottom controls', () => {
  for (const check of ['_edgeBackEnabled && _edgeBackRoute.length>0', 'UIUserInterfaceIdiomPhone', 'UISceneActivationStateForegroundActive', 'UIInterfaceOrientationPortrait', 'window.rootViewController.presentedViewController==nil', 'self.bounds.size.height-_edgeBackExcludedBottom']) expect(edge).toContain(check);
});
test('commit occurs once only at ended with unchanged route/visit/window/geometry', () => {
  expect(edge).toContain('gesture.state!=UIGestureRecognizerStateEnded || _edgeBackCommitted');
  expect(edge).toContain('UIGestureRecognizerStateCancelled || gesture.state==UIGestureRecognizerStateFailed');
  expect(edge).toContain('_edgeBackBeganRevision!=_edgeBackRevision');
  expect(edge).toContain('![_edgeBackBeganRoute isEqual:_edgeBackRoute]');
  expect(edge).toContain('_edgeBackBeganWindow!=self.window');
  expect(edge).toContain('!CGSizeEqualToSize(_edgeBackBeganSize,self.bounds.size)');
  // One static call site is interactive completion; one is legacy discrete fallback.
  expect(edge.match(/emitter->onBackRequest/g)).toHaveLength(2);
});
test('scroll competition is local and direction-filtered; recycle invalidates intent', () => {
  expect(edge).toContain('velocity.x>0 && fabs(velocity.x)>fabs(velocity.y)');
  expect(edge).toContain('shouldBeRequiredToFailByGestureRecognizer:');
  expect(edge).toContain('[other.view isDescendantOfView:self]');
  expect(edge).toContain('other==((UIScrollView *)other.view).panGestureRecognizer');
  expect(edge).toContain('_edgeBackPan.enabled=NO; _edgeBackEnabled=NO; _edgeBackRoute=nil');
  expect(edge).toContain('_edgeBackPan.delegate=nil');
});

const edgeMethod = name => {
  const start = edge.indexOf(`)${name}`);
  expect(start).toBeGreaterThanOrEqual(0);
  return edge.slice(start).split(/\n- \(/)[0];
};
test('work detail uses native interactive path only with an explicit real backdrop', () => {
  const handle = edgeMethod('handleEdgeBack');
  expect(handle).toContain('if((_edgeBackPlayerClose || _edgeBackdropNativeId.length>0) && ![self beginInteractiveEdge])');
  expect(handle).toContain('if(_edgeBackPlayerClose || _edgeBackdropNativeId.length>0)');
  expect(handle).toContain('if(_edgePhase!=1) return'); // requested but missing backdrop fails closed
  const interactive = handle.split('if(_edgeBackPlayerClose || _edgeBackdropNativeId.length>0)')[1].split('if(gesture.state==UIGestureRecognizerStateCancelled || gesture.state==UIGestureRecognizerStateFailed)')[0];
  expect(interactive).toContain('UIGestureRecognizerStateChanged');
  expect(interactive).not.toContain('onBackRequest');
  expect(edgeMethod('beginInteractiveEdge')).toContain('backdrop.superview!=self.superview');
});
test('work completion emits the captured visit once after animation, separately from VLC close', () => {
  const settle = edgeMethod('settleInteractiveEdge');
  expect(settle).toContain('if(_edgePhase!=1) return');
  expect(settle).toContain('_edgePhase=2; _edgeBackCommitted=YES');
  expect(settle).toContain('_edgeAnimationEpoch!=epoch');
  expect(settle).toContain('position!=UIViewAnimatingPositionEnd');
  expect(settle).toContain('![strongSelf edgeTransactionValid]');
  const branches = settle.split('if(strongSelf->_edgeBackPlayerClose)')[1].split('} else {');
  expect(branches[0]).toContain('requestPortraitEdgeCloseWithIdentity:');
  expect(branches[0]).not.toContain('onBackRequest');
  expect(branches[1]).toContain('emitter->onBackRequest');
  expect(branches[1]).toContain('strongSelf->_edgeBackBeganRoute');
  expect(branches[1]).toContain('strongSelf->_edgeBackGestureId');
  expect(branches[1]).not.toContain('requestPortraitEdgeCloseWithIdentity:');
  expect(settle.match(/emitter->onBackRequest/g)).toHaveLength(1);
  expect(settle.indexOf('emitter->onBackRequest')).toBeGreaterThan(settle.indexOf('addCompletion:'));
  expect(edgeMethod('edgeTransactionValid')).toContain('_eventEmitter!=nullptr && _edgeBackBeganRoute.length>0');
  expect(edgeMethod('restoreEdgePresentation')).not.toContain('onBackRequest');
});

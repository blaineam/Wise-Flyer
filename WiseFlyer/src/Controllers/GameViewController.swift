//
//  GameViewController.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import UIKit
import SpriteKit
import QuartzCore
import GameKit
class GameViewController: UIViewController, SceneDelegate, GKGameCenterControllerDelegate {
    func rankingsView() -> UIButton {
        return self.RankingsButton
    }
    
    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController){
        gameCenterViewController.dismiss(animated: true, completion: nil)
    }
    
    @IBOutlet
    var gameView: SKView!
    @IBOutlet
    var getReadyView: UIView!
    @IBOutlet
    var gameOverView: UIView!
    @IBOutlet
    var medalImageView: UIImageView!
    @IBOutlet
    var currentScore: UILabel!
    @IBOutlet
    var bestScoreLabel: UILabel!
    
    @IBOutlet var RankingsButton: UIButton!
    
    
    var scene: Scene?
    var flash: UIView?
    var musicPlayer:MusicPlayer?
	
    override init(nibName nibNameOrNil: String!, bundle nibBundleOrNil: Bundle!) {
		scene = Scene(size: gameView.bounds.size)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
	}
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }

    convenience init() {
        self.init(nibName: nil, bundle: nil)
    }

    
    override func viewDidLoad()  {
        super.viewDidLoad()
        GameCenter().authenticateLocalPlayer()
        // Create and configure the scene.
        let size = gameView.bounds.size
        if(UIDevice.current.userInterfaceIdiom == .pad){
            self.scene = Scene(size: CGSize(width: size.width/2, height: size.height/2))
        } else {
            self.scene = Scene(size: size)
        }
        self.scene!.scaleMode = .aspectFill
        self.scene!.sceneDelegate = self
        
        // Present the scene
        self.gameOverView.alpha = 0
        self.gameOverView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)

        self.gameView.presentScene(scene)
        do {
            self.musicPlayer = try MusicPlayer(filename: "TechyOwlFlyerMusic", type: "mp3")
            self.musicPlayer?.play()
        }catch {}
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        self.musicPlayer?.stop();
    }
    
    override func viewWillAppear(_ animated: Bool) {
        self.musicPlayer?.play();
    }
    
    @IBAction func openLeaderboard(_ sender: Any) {
        print("ran")
        GameCenter().showLeaderboard(delegate: self);
        
    }
    
    func openLeaderBoard(sender:UIButton) {
        print("ran")
        GameCenter().showLeaderboard(delegate: self);
    }
    
    @objc func handleTap(gestureRecognizer: UIGestureRecognizer) {
        var point = gestureRecognizer.location(in: self.view)
        point = self.RankingsButton.convert(point, from:self.view)
        if self.RankingsButton.bounds.contains(point){
            GameCenter().showLeaderboard(delegate: self);
        }
        self.scene?.isUserInteractionEnabled = true;
        self.gameView.removeGestureRecognizer(gestureRecognizer)
        self.scene?.startGame()
    }
    
    func eventStart() {
        UIView.animate(withDuration: 0.2, animations: {
        self.gameOverView.alpha = 0
        self.gameOverView.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        self.flash!.alpha = 0
        self.getReadyView.alpha = 1
            }, completion: {
                (Bool) -> Void in self.flash!.removeFromSuperview()
            });
    }
    
    func eventPlay() {
        UIView.animate(withDuration: 0.5, animations: {
            self.getReadyView.alpha = 0
		});
    }
    
    func eventBirdDeath() {
        self.flash = UIView(frame: self.view.frame)
        self.flash!.backgroundColor = UIColor.white
        self.flash!.alpha = 0.9
        
        // shakeFrame
        
        UIView.animate(withDuration: 0.6, delay: 0.0, options: UIView.AnimationOptions.curveEaseIn, animations: {
            // Display game over
            self.flash!.alpha = 0.4
            self.gameOverView.alpha = 1
            self.gameOverView.transform = CGAffineTransform(scaleX: 1, y: 1)
            
            // Set medal based on Game Center best score
            Score.bestScore { (bestScore) in
                DispatchQueue.main.async {
                    if(bestScore >= 30){
                        self.medalImageView.image = UIImage(named: "medal_platinum")
                    }else if (bestScore >= 20){
                        self.medalImageView.image = UIImage(named: "medal_gold")
                    }else if (bestScore >= 10){
                        self.medalImageView.image = UIImage(named: "medal_silver")
                    }else if (bestScore >= 0){
                        self.medalImageView.image = UIImage(named: "medal_bronze")
                    }else{
                        self.medalImageView.image = nil
                    }
                }
            }
            
            // Set scores
            self.currentScore.text = NSString(format: "%li", self.scene!.score) as String
            self.bestScoreLabel.text = String(Score.bestScoreCache())
            self.scene?.isUserInteractionEnabled = false;
            let tapGesture = UITapGestureRecognizer.init(target: self, action: #selector(self.handleTap));
            tapGesture.cancelsTouchesInView = false
            self.gameView.addGestureRecognizer(tapGesture)
            },
            completion: {(Bool) -> Void in self.flash!.isUserInteractionEnabled = false})

    }
    
    func shakeFrame() {
        let animation = CABasicAnimation(keyPath: "position")
        animation.duration = 0.05
        animation.repeatCount = 4
        animation.autoreverses = true
        let fromPoint = CGPoint(x: self.view.center.x - 4.0, y: self.view.center.y)
        let toPoint = CGPoint(x: self.view.center.x + 4.0, y: self.view.center.y)
        
        let fromValue = NSValue(cgPoint: fromPoint)
        let toValue = NSValue(cgPoint: toPoint)
        animation.fromValue = fromValue
        animation.toValue = toValue
        self.view.layer.add(animation, forKey: "position")
    }
    
}
